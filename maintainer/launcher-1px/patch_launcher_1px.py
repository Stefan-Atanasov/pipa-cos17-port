#!/usr/bin/env python3
"""Low screen resolution: app close animation lands as a square-ish icon, then snaps round (BUGS 208, 2026-12-10).

   python3 -I patch_launcher_1px.py in/OplusLauncher.apk out/OplusLauncher.apk

OplusLauncher IconDrawableLoader.getIconResultForAsync measures the app icon's corner radius from its bitmap
(u1c.a) and compares it with the calculated radius; when they agree within a tolerance it marks the icon
"support1px": the close animation then uses the 1px-exact floating icon (IconDrawableView, supportIconExtended).
That path is drawn pixel exact for the panel; at Screen resolution Low (OPPO fake resolution, the launcher at
1440x2304, SurfaceFlinger scales 1.25x) it lands as a squarer shape and the real icon snaps in after the animation.
Log at High (2880x1800): support1px false -> IconScaleDrawable, no jump; at Low: support1px true -> the jump.
Edit: the match result `const/4 v4, #1` after `cmpg-float v5, v5, v17 / if-gtz v5 / move v5, v4` becomes #0 (same
size), so every app icon takes the scaled floating icon, as at High. The big-folder branch is left as it is.
The dex is changed in place (stored entry); only the dex checksum/SHA-1 and the zip CRCs change, the signing block
stays (docs/GOTCHAS.md "Patching a system app"). Any count other than one match aborts (another launcher version).
"""
import hashlib, io, struct, sys, zipfile, zlib

OLD = bytes.fromhex('2e050511 3c050500 0145 1214 2806')
NEW = bytes.fromhex('2e050511 3c050500 0145 1204 2806')
CLS = b'Lcom/android/launcher3/anim/iconsurfacemanager/loader/IconDrawableLoader;'


def patch_dex(d):
    d = bytearray(d)
    n = d.count(OLD)
    if n != 1:
        sys.exit(f'pattern found {n} times (expected 1): other launcher version, check the method by hand')
    o = d.find(OLD)
    d[o:o + len(OLD)] = NEW
    d[12:32] = hashlib.sha1(d[32:]).digest()
    struct.pack_into('<I', d, 8, zlib.adler32(bytes(d[12:])) & 0xffffffff)
    print(f'patched at dex offset {o + 10:#x}')
    return bytes(d)


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    # the dex that defines IconDrawableLoader holds the pattern (others only refer to the class)
    hits = [i for i in z.infolist() if i.filename.endswith('.dex') and CLS in z.read(i.filename)
            and OLD in z.read(i.filename)]
    if len(hits) != 1:
        sys.exit(f'{len(hits)} dex files with IconDrawableLoader and the pattern (expected 1)')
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
