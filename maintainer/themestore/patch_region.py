#!/usr/bin/env python3
"""Theme Store: ignore the OPPO account's country (BUGS 232, user 2026-11-28).

The China Theme Store (com.heytap.themestore 17.11.18, my_stock/del-app/KeKeThemeSpace) takes its content region from
the signed-in account: UserInfoManager.B() returns AcAccountInfo.getCountry(), and only when that is empty the SIM
country, then the device region. With a non-China account (for example HK) the store switches to that region's
content, which the China store does not have: "No Data". Signed out, the same code gives CN and everything loads.
The patch makes B() skip the account country, so the store always uses the SIM / device region:
    if-eqz v0, +0xd  (0038 000d, null check of the account view model)  ->  goto +0xd ; nop  (0d28 0000)
Sign-in, paid themes and the account itself are not changed.
v10.4 (BUGS 232 reopened 2026-11-30): B() then took DeviceUtilKt.b() = the SIM country, and OPPO mobile-data sharing
from a phone gives the tablet a virtual SIM (country "de" on the maintainer tablet): "No Data" again. The second patch
replaces that call and its move-result with const/4 v0, 0 + nops, so B() goes on to z9.d() = the device region (CN):
    invoke-static {} DeviceUtilKt.b() ; move-result-object v0  (0071 xxxx 0000 000c)  ->  0012 0000 0000 0000

The dex is deflated in this APK. The tool re-deflates it and pads the local header's extra field, so every later
zip offset stays the same; only this entry's CRC and compressed size change in the central directory. OPPO's
signing block stays as it is. Android does not check the APK digest of apps on read-only system partitions, so the
APK must be installed as a system app (my_stock/app), not from del-app (del-app apps are not SYSTEM: full check).

versionCode 1711180 -> 1711182 (v10.4; v10.3 had 1711181 with the first patch only): ColorOS installs del-app apps as a copy in /data/app (v10.2 users
have the unpatched copy there). Android keeps a /data copy as an "update" when its version is the same as or higher
than the new system app; with a higher system version it removes the /data copy at the boot and uses the system app
(stock rule). An App Market update (17.23.x) stays higher and stays installed.

Usage (plain python3): patch_region.py <KeKeThemeSpace.apk in> <out>
Stops if the code is not exactly as expected.
"""
import importlib.util
import io
import os
import struct
import sys
import zipfile
import zlib

_spec = importlib.util.spec_from_file_location(
    'patch_ipemanager', os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'ipe-fluid', 'patch_ipemanager.py'))
_ipe = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_ipe)
Dex = _ipe.Dex

CLS = 'Lcom/nearme/themespace/UserInfoManager;'
NAME = 'B'
SIG = '()Ljava/lang/String;'
# sget-object v0 ; if-eqz v0,+0xd ; invoke-virtual {v0} q3.j() ; move-result-object v0 ; if-eqz v0,+7 ;
# invoke-virtual {v0} AcAccountInfo.getCountry() ; move-result-object v0 ; goto +2 ; const/4 v0,0
OLD = [0x0062, None, 0x0038, 0x000d, 0x106e, None, 0x0000, 0x000c, 0x0038, 0x0007,
       0x106e, None, 0x0000, 0x000c, 0x0228, 0x0012]
NEW_2_3 = (0x0d28, 0x0000)
# units 24-27: invoke-static {} DeviceUtilKt.b() ; move-result-object v0  ->  const/4 v0, 0 ; nop ; nop ; nop
SIM_AT = 24
SIM_OLD = (0x0071, None, 0x0000, 0x000c)
SIM_NEW = (0x0012, 0x0000, 0x0000, 0x0000)


def patch_dex(data):
    d = Dex(data)
    co = d.code_off(CLS, NAME, SIG)
    insns = struct.unpack_from('<I', d.b, co + 12)[0]
    assert insns == 53, f'{NAME}: {insns} code units, expected 53'
    base = co + 16
    units = [struct.unpack_from('<H', d.b, base + 2 * k)[0] for k in range(len(OLD))]
    for k, (u, want) in enumerate(zip(units, OLD)):
        assert want is None or u == want, f'unit {k}: {u:04x}, expected {want:04x}'
    m = struct.unpack_from('<H', d.b, base + 22)[0]
    name = d.string(struct.unpack_from('<I', d.b, d.met_o + 8 * m + 4)[0])
    assert name == 'getCountry', f'unit 11 calls {name}, expected getCountry'
    struct.pack_into('<HH', d.b, base + 4, *NEW_2_3)
    sim = [struct.unpack_from('<H', d.b, base + 2 * (SIM_AT + k))[0] for k in range(4)]
    for k, (u, want) in enumerate(zip(sim, SIM_OLD)):
        assert want is None or u == want, f'unit {SIM_AT + k}: {u:04x}, expected {want:04x}'
    c, _, n = struct.unpack_from('<HHI', d.b, d.met_o + 8 * sim[1])
    assert (d.type(c), d.string(n)) == ('Lcom/nearme/themespace/util/DeviceUtilKt;', 'b'), \
        f'unit {SIM_AT} calls {d.type(c)}->{d.string(n)}, expected DeviceUtilKt->b'
    struct.pack_into('<4H', d.b, base + 2 * SIM_AT, *SIM_NEW)
    d.fix_header()
    return bytes(d.b)


def deflate(data, csize_max):
    """Raw deflate no larger than csize_max, and not 1-3 bytes smaller (padding needs 0 or >= 4 bytes)."""
    for level in (9, 8, 7, 6):
        for mem in (9, 8):
            for strat in (zlib.Z_DEFAULT_STRATEGY, zlib.Z_FILTERED):
                c = zlib.compressobj(level, zlib.DEFLATED, -15, mem, strat)
                out = c.compress(data) + c.flush()
                pad = csize_max - len(out)
                if pad == 0 or pad >= 4:
                    return out
    raise SystemExit('cannot re-deflate into the old size')


# stock versionCode -> ours (+2: higher than a same-version /data copy). C.07 17.11.18 -> 1711182 (v10.4), C.09
# 17.12.10 -> 1711212.
VC_MAP = {1711180: 1711182, 1711210: 1711212}
RID_VERSION_CODE = 0x0101021b


def bump_version(axml):
    """AndroidManifest.xml (binary XML): <manifest android:versionCode> stock -> VC_MAP[stock], same size."""
    b = bytearray(axml)
    assert struct.unpack_from('<HHI', b, 0)[0] == 0x0003, 'not binary XML'
    off = 8
    t, hs, sz = struct.unpack_from('<HHI', b, off)
    assert t == 0x0001, 'no string pool'
    off += sz
    t, hs, sz = struct.unpack_from('<HHI', b, off)
    assert t == 0x0180, 'no resource map'
    resmap = struct.unpack_from('<%dI' % ((sz - 8) // 4), b, off + 8)
    off += sz
    while off < len(b):
        t, hs, sz = struct.unpack_from('<HHI', b, off)
        if t == 0x0102:   # first start element = <manifest>
            astart, asize, acnt = struct.unpack_from('<HHH', b, off + 24)
            for k in range(acnt):
                a = off + 16 + astart + k * asize
                name, raw = struct.unpack_from('<II', b, a + 4)
                if name < len(resmap) and resmap[name] == RID_VERSION_CODE:
                    vtype, data = b[a + 15], struct.unpack_from('<I', b, a + 16)[0]
                    assert vtype in (0x10, 0x11) and raw == 0xffffffff, 'versionCode is not a plain int'
                    assert data in VC_MAP, f'versionCode {data}, expected one of {sorted(VC_MAP)}'
                    struct.pack_into('<I', b, a + 16, VC_MAP[data])
                    print(f'versionCode {data} -> {VC_MAP[data]}')
                    return bytes(b)
            raise SystemExit('<manifest> has no versionCode')
        off += sz
    raise SystemExit('no <manifest> element')


def replace_entry(apk, info, new):
    """Put new content into a deflated entry in place: same local header position and same entry size (pad)."""
    assert info.compress_type == zipfile.ZIP_DEFLATED, f'{info.filename}: compress type {info.compress_type}'
    assert not info.flag_bits & 0x8, f'{info.filename}: data descriptor not handled'
    lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    comp = deflate(new, info.compress_size)
    pad = info.compress_size - len(comp)
    crc = zlib.crc32(new) & 0xffffffff
    if pad:
        # move the file name, then a padding extra record (zipalign's id 0xd935) after the old extra field
        ext = bytes(apk[lh + 30 + n:lh + 30 + n + x]) + struct.pack('<HH', 0xd935, pad - 4) + b'\0' * (pad - 4)
        struct.pack_into('<H', apk, lh + 28, x + pad)
        apk[lh + 30 + n:off + info.compress_size] = ext + comp
    else:
        apk[off:off + len(comp)] = comp
    struct.pack_into('<III', apk, lh + 14, crc, len(comp), len(new))
    eocd = apk.rfind(b'PK\x05\x06')
    p = struct.unpack_from('<I', apk, eocd + 16)[0]
    while apk[p:p + 4] == b'PK\x01\x02':
        fn, ex, cm = struct.unpack_from('<HHH', apk, p + 28)
        if struct.unpack_from('<I', apk, p + 42)[0] == lh:
            struct.pack_into('<II', apk, p + 16, crc, len(comp))
            break
        p += 46 + fn + ex + cm
    else:
        raise SystemExit('central directory entry not found')
    print(f'{info.filename}: patched, crc32 {crc:08x}, deflate {len(comp)} + pad {pad}')


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = None
    for i in z.infolist():
        if i.filename.endswith('.dex') and CLS[1:-1].encode() in z.read(i.filename):
            try:
                Dex(z.read(i.filename)).code_off(CLS, NAME, SIG)
            except SystemExit:
                continue
            assert info is None, 'code in two dex files'
            info = i
    assert info, f'no dex with {CLS}->{NAME}'
    size = len(apk)
    new = patch_dex(z.read(info.filename))
    replace_entry(apk, info, new)
    man = z.getinfo('AndroidManifest.xml')
    newman = bump_version(z.read(man.filename))
    replace_entry(apk, man, newman)
    assert len(apk) == size, 'size changed'
    zo = zipfile.ZipFile(io.BytesIO(apk))
    zo.testzip()
    assert zo.read(info.filename) == new and zo.read(man.filename) == newman
    open(dst, 'wb').write(apk)

if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
