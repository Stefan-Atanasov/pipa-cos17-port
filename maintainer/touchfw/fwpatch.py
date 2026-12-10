#!/usr/bin/env python3
"""fwpatch.py - patch a Novatek NT36532 (cascade) firmware bin and fix all CRCs
the nt36xxx driver / bootloader HW-CRC path checks.

Usage:
  fwpatch.py verify IN.bin                 recompute all CRCs, compare with stored
  fwpatch.py patch IN.bin OUT.bin SPEC...  apply patches, fix CRCs, write OUT.bin
     SPEC = OFFSET:OLDHEX:NEWHEX   (OFFSET = bin file offset, hex)
            ilm:ADDR:OLD:NEW       (ILM SRAM address -> bin = ILM.BIN_addr + ADDR)
            dlm:ADDR:OLD:NEW       (DLM SRAM address, e.g. 0x100094)
            @file                  (one SPEC per line, '#' comments allowed)
     --ver N   also set FW version byte (and its bar byte = 0xFF-N)

What the driver checks (drivers/input/touchscreen/nt36532/nt36xxx_fw_update.c, hw_crc=3 bytes):
  - "NVT" end flag at the end of a 4 KiB sector -> fw_need_write_size
  - bin[fw_need_write_size-0x1000] + bin[...+1] == 0xFF (FW_VER + FW_VER_BAR)
  - header: [0x00] ILM {BIN,SRAM,size}, [0x0c] DLM {BIN,SRAM,size}, CRC ILM @0x18, DLM @0x1c
    info sections from 0x30 (16 bytes: SRAM,size,BIN,crc); cascade flag bin[0x20]&2 -> info
    sections up to end/2 plus the 2nd header entry at end-0x10. Only entries with size!=0 are
    compared (nvt_check_fw_checksum); with hw_crc the driver does NOT compute CRCs itself, it
    passes the stored values to the chip, whose CRC engine checks the loaded SRAM.
  - CRC algorithm (verified on v25/v18): CRC-32/MPEG-2 (poly 0x04C11DB7, init 0xFFFFFFFF,
    no reflection, no xorout) over size+1 bytes, each little-endian 32-bit word fed MSB first.
    For the 256-byte header partitions (size 0xff) the CRC is the last word of the block and
    covers the first 0xfc bytes.
  - v25 has two headers (0x000 master, 0x100 cascade slave); both carry the ILM/DLM CRCs.
"""
import struct, sys

_T = []
for i in range(256):
    c = i << 24
    for _ in range(8):
        c = ((c << 1) ^ 0x04C11DB7) & 0xFFFFFFFF if c >> 31 else (c << 1) & 0xFFFFFFFF
    _T.append(c)


def crc_nvt(data):
    if len(data) % 4:
        data = data + b'\0' * (4 - len(data) % 4)
    c = 0xFFFFFFFF
    for i in range(0, len(data), 4):
        for x in (data[i + 3], data[i + 2], data[i + 1], data[i]):
            c = ((c << 8) & 0xFFFFFFFF) ^ _T[((c >> 24) ^ x) & 0xFF]
    return c


def u32(b, o):
    return struct.unpack_from('<I', b, o)[0]


def end_flag_size(b):
    for i in range(len(b) // 0x1000, 0, -1):
        if bytes(b[i * 0x1000 - 3:i * 0x1000]) in (b'NVT', b'MOD'):
            return i * 0x1000
    raise SystemExit('no NVT/MOD end flag')


def partitions(b):
    """Return list of dicts: name, crc_off (where CRC is stored), bin, size(+1 = length)."""
    end = u32(b, 0)
    casc = (b[0x20] >> 1) & 1
    parts = []
    for i, name in enumerate(('ILM', 'DLM')):
        binaddr, sram, size = struct.unpack_from('<3I', b, i * 12)
        parts.append(dict(name=name, hdr=0, bin=binaddr, sram=sram, size=size, crc_off=0x18 + 4 * i))
    # info sections (driver order); header blocks last so their CRC sees the updated data CRCs
    pos, lim = 0x30, (end // 2 if casc else end)
    infos = []
    while pos < lim:
        infos.append(pos)
        pos += 0x10
    if casc:
        infos.append(end - 0x10)
    for p in infos:
        sram, size, binaddr, _ = struct.unpack_from('<4I', b, p)
        parts.append(dict(name='info@%03x' % p, hdr=0, bin=binaddr, sram=sram, size=size, crc_off=p + 12))
    # the cascade 2nd header (0x100) duplicates ILM/DLM entries + CRCs at 0x118/0x11c
    if casc and end >= 0x200:
        for i, name in enumerate(('ILM(hdr2)', 'DLM(hdr2)')):
            binaddr, sram, size = struct.unpack_from('<3I', b, 0x100 + i * 12)
            parts.append(dict(name=name, hdr=1, bin=binaddr, sram=sram, size=size, crc_off=0x118 + 4 * i))
    return parts


def compute(b, p):
    if p['size'] == 0:
        return None
    n = p['size'] + 1
    blk = bytes(b[p['bin']:p['bin'] + n])
    if p['crc_off'] == p['bin'] + n - 4:      # header block: CRC is its own last word
        blk = blk[:-4]
    return crc_nvt(blk)


def fix_all(b):
    """Recompute data CRCs first, header-block CRCs last. Returns list of (name, old, new)."""
    parts = partitions(b)
    data = [p for p in parts if p['size'] and not (p['bin'] < 0x200 and p['crc_off'] == p['bin'] + p['size'] - 3)]
    hdrs = [p for p in parts if p not in data and p['size']]
    out = []
    for p in data + hdrs:
        new = compute(b, p)
        old = u32(b, p['crc_off'])
        struct.pack_into('<I', b, p['crc_off'], new)
        out.append((p, old, new))
    return out


def report(b, title):
    print(title)
    ok = True
    for p in partitions(b):
        stored = u32(b, p['crc_off'])
        calc = compute(b, p)
        if calc is None:
            print('  %-11s BIN %06x size %06x  stored %08x  (size 0: ignored by driver)' % (p['name'], p['bin'], p['size'], stored))
            continue
        m = 'OK' if calc == stored else 'MISMATCH'
        ok &= calc == stored
        print('  %-11s BIN %06x size %06x  stored %08x calc %08x  %s' % (p['name'], p['bin'], p['size'], stored, calc, m))
    w = end_flag_size(b)
    v, vb = b[w - 0x1000], b[w - 0x1000 + 1]
    print('  end flag size %#x, FW_VER %#04x + BAR %#04x = %#x %s' % (w, v, vb, v + vb, 'OK' if v + vb == 0xFF else 'BAD'))
    return ok and v + vb == 0xFF


def parse_spec(s, b):
    parts = s.split(':')
    if parts[0] in ('ilm', 'dlm'):
        kind, addr, old, new = parts
        addr = int(addr, 16)
        binaddr, sram, size = struct.unpack_from('<3I', b, 0 if kind == 'ilm' else 12)
        off = binaddr + addr - sram
        if not (0 <= addr - sram <= size):
            raise SystemExit('%s address %x outside partition' % (kind, addr))
    else:
        off, old, new = parts
        off = int(off, 16)
    old, new = bytes.fromhex(old), bytes.fromhex(new)
    if len(old) != len(new):
        raise SystemExit('old/new length differ in ' + s)
    return off, old, new


def main(a):
    if len(a) >= 2 and a[0] == 'verify':
        b = bytearray(open(a[1], 'rb').read())
        sys.exit(0 if report(b, 'verify ' + a[1]) else 1)
    if len(a) >= 3 and a[0] == 'patch':
        b = bytearray(open(a[1], 'rb').read())
        if not report(b, 'input ' + a[1]):
            raise SystemExit('input CRCs do not verify - refusing')
        specs, ver, it = [], None, iter(a[3:])
        for s in it:
            if s == '--ver':
                ver = int(next(it), 0)
            elif s.startswith('@'):
                for ln in open(s[1:]):
                    ln = ln.split('#')[0].strip()
                    if ln:
                        specs.append(ln)
            else:
                specs.append(s)
        cover = [p for p in partitions(b) if p['size'] and p['bin'] >= 0x200]
        for s in specs:
            off, old, new = parse_spec(s, b)
            cur = bytes(b[off:off + len(old)])
            if cur != old:
                raise SystemExit('@%#x expected %s found %s' % (off, old.hex(), cur.hex()))
            if not any(p['bin'] <= off and off + len(new) <= p['bin'] + p['size'] + 1 for p in cover):
                print('  WARNING: %#x not inside a CRC-covered partition' % off)
            b[off:off + len(new)] = new
            print('  patched %#07x: %s -> %s' % (off, old.hex(), new.hex()))
        if ver is not None:
            w = end_flag_size(b)
            b[w - 0x1000], b[w - 0x1000 + 1] = ver & 0xFF, 0xFF - (ver & 0xFF)
            print('  FW_VER set to %#04x' % ver)
        for p, old, new in fix_all(b):
            if old != new:
                print('  %-11s CRC %08x -> %08x' % (p['name'], old, new))
        if not report(b, 'output ' + a[2]):
            raise SystemExit('output does not verify')
        open(a[2], 'wb').write(b)
        return
    print(__doc__)
    sys.exit(2)


if __name__ == '__main__':
    main(sys.argv[1:])
