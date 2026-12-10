#!/usr/bin/env python3
"""payload_extract.py OTA.zip|payload.bin PARTITION OUT.img: extract one partition from a FULL A/B OTA payload.
Minimal protobuf reader (no dependencies); full payloads only (REPLACE, REPLACE_BZ, REPLACE_XZ, REPLACE_ZSTD, ZERO,
DISCARD). Used for donor partitions the port does not unpack by default (e.g. vendor for /vendor/etc/perf configs)."""
import bz2, lzma, struct, sys, zipfile


def varint(b, i):
    r = s = 0
    while True:
        c = b[i]; i += 1; r |= (c & 0x7F) << s; s += 7
        if c < 0x80: return r, i


def fields(b):
    i, out = 0, []
    while i < len(b):
        k, i = varint(b, i); f, t = k >> 3, k & 7
        if t == 0: v, i = varint(b, i)
        elif t == 2: n, i = varint(b, i); v = b[i:i + n]; i += n
        elif t == 1: v = b[i:i + 8]; i += 8
        elif t == 5: v = b[i:i + 4]; i += 4
        else: raise ValueError(f"wire type {t}")
        out.append((f, v))
    return out


def main():
    src, part, out = sys.argv[1:4]
    if zipfile.is_zipfile(src):
        z = zipfile.ZipFile(src); info = z.getinfo('payload.bin')
        assert info.compress_type == zipfile.ZIP_STORED, "payload.bin must be stored"
        fh = open(src, 'rb'); fh.seek(info.header_offset)
        hdr = fh.read(30); base = info.header_offset + 30 + struct.unpack('<H', hdr[26:28])[0] + struct.unpack('<H', hdr[28:30])[0]
    else:
        fh = open(src, 'rb'); base = 0
    fh.seek(base); h = fh.read(24)
    assert h[:4] == b'CrAU', "not a payload"
    ver, msize = struct.unpack('>QQ', h[4:20]); sigsize = struct.unpack('>I', h[20:24])[0] if ver >= 2 else 0
    hlen = 24 if ver >= 2 else 20
    fh.seek(base + hlen); man = fh.read(msize)
    data0 = base + hlen + msize + sigsize
    bs = 4096
    for f, v in fields(man):
        if f == 3: bs = v
    for f, v in fields(man):
        if f != 13: continue
        pf = fields(v)
        name = next(x for k, x in pf if k == 1).decode()
        if name != part: continue
        ops = [fields(x) for k, x in pf if k == 8]
        with open(out, 'wb') as o:
            for n, op in enumerate(ops):
                d = dict((k, x) for k, x in op if k not in (6,))
                typ, off, ln = d.get(1, 0), d.get(2, 0), d.get(3, 0)
                ext = [dict(fields(x)) for k, x in op if k == 6]
                if typ in (6, 7):  # ZERO / DISCARD
                    for e in ext: o.seek(e.get(1, 0) * bs); o.write(b'\0' * e.get(2, 0) * bs)
                    continue
                fh.seek(data0 + off); blob = fh.read(ln)
                if typ == 0: raw = blob
                elif typ == 1: raw = bz2.decompress(blob)
                elif typ == 8: raw = lzma.decompress(blob)
                elif typ == 14:
                    import zstandard; raw = zstandard.ZstdDecompressor().decompress(blob, max_output_size=1 << 30)
                else: sys.exit(f"op type {typ} not supported (delta payload?)")
                p = 0
                for e in ext:
                    sz = e.get(2, 0) * bs; o.seek(e.get(1, 0) * bs); o.write(raw[p:p + sz]); p += sz
        print(f"{part}: {len(ops)} ops -> {out}"); return
    sys.exit(f"partition {part} not in payload")


main()
