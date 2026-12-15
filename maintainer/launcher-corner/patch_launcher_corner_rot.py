#!/usr/bin/env python3
"""BUGS 304 (2026-12-15): app open/close animation develops huge stadium corners after portrait<->landscape rotations.

   python3 -I patch_launcher_corner_rot.py in/OplusLauncher.apk out/OplusLauncher.apk

Cause (reproduced live on pt231, OplusLauncher com.oplus.quickstep.utils.b.a(), RoundCornerLoader):
  1. On a tablet (bo9.d() == true), RoundCornerLoader computes iMin = currentSize.x instead of min(x, y).
  2. When resolution_switch_support is enabled (step db), RoundCornerLoader scales its cached radius in place:
     this.a = (int)(this.a * (iMin / getStableDisplaySize().x)).
  3. pipa's panel is native portrait (stableDisplaySize.x = 1800), so in landscape currentSize.x = 2880 -> ratio 1.6.
     Every portrait <-> landscape rotation multiplies this.a by 1.6x without resetting to the base radius (46 px):
     57.5 -> 91.25 -> 145.0 -> 231.25 -> 370.0 -> 591.25 (stadium corners).

Fix: change `if-eqz v3, +5` (3803 0500) to `goto +5; nop` (2805 0000) so RoundCornerLoader always uses
Math.min(currentSize.x, currentSize.y) (1800 at High, 1440 at Low in both orientations), matching pipa's
portrait-native stableDisplaySize.x (1800). Same-size in-place dex edit: signing block stays.
"""
import hashlib, io, struct, sys, zipfile, zlib

OLD = bytes.fromhex('54227a07 38030500 5222b601 2809 5223b601 5222b701')
NEW = bytes.fromhex('54227a07 28050000 5222b601 2809 5223b601 5222b701')
CLS = b'Lcom/oplus/quickstep/utils/b;'


def patch_dex(d):
    d = bytearray(d)
    n = d.count(OLD)
    if n != 1:
        sys.exit(f'pattern found {n} times (expected 1): other launcher version, check RoundCornerLoader.a() by hand')
    o = d.find(OLD)
    d[o:o + len(OLD)] = NEW
    d[12:32] = hashlib.sha1(d[32:]).digest()
    struct.pack_into('<I', d, 8, zlib.adler32(bytes(d[12:])) & 0xffffffff)
    print(f'patched RoundCornerLoader.a() at dex offset {o + 4:#x}')
    return bytes(d)


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    hits = [i for i in z.infolist() if i.filename.endswith('.dex') and CLS in z.read(i.filename)
            and OLD in z.read(i.filename)]
    if len(hits) != 1:
        sys.exit(f'{len(hits)} dex files with RoundCornerLoader and the pattern (expected 1)')
    info = hits[0]
    if info.compress_type != 0:
        sys.exit(f'{info.filename} is deflated: see themestore/patch_region.py')
    lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    old = bytes(apk[off:off + info.file_size])
    new = patch_dex(old)
    assert len(new) == len(old)
    apk[off:off + len(new)] = new
    crc = zlib.crc32(new) & 0xffffffff
    struct.pack_into('<I', apk, lh + 14, crc)
    eocd = apk.rfind(b'PK\x05\x06')
    p = struct.unpack_from('<I', apk, eocd + 16)[0]
    while apk[p:p + 4] == b'PK\x01\x02':
        fn, ex, cm = struct.unpack_from('<HHH', apk, p + 28)
        if struct.unpack_from('<I', apk, p + 42)[0] == lh:
            struct.pack_into('<I', apk, p + 16, crc)
            break
        p += 46 + fn + ex + cm
    else:
        sys.exit('central directory entry not found')
    open(dst, 'wb').write(apk)
    print(f'{info.filename}: patched in place, crc32 {crc:08x}')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
