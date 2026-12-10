#!/usr/bin/env python3
"""Step d5 (test): OplusLauncher Taskbar live blur off while the bar fades/slides (app open/close).

TransientTaskbarBlurBackgroundView.onSetBackgroundAlpha(View, float a) sets blurRadius = a * 800 and tint = a * 0.3|0.15.
While a < 1 the Taskbar SurfaceView carries a background blur, which forces SurfaceFlinger to GPU-compose the whole
screen (~18 frames per open/close, BUGS 267). Patch: radius = (a < 1) ? 0 : a * 800; tint unchanged.
Same-size rewrite of the 58-unit method (theme branch tidied, 2 redundant reloads dropped), in place in the stored dex
(only dex checksum + zip CRCs change), like d4.
usage: patch_blur_slide.py <OplusLauncher.apk> <out.apk>   (needs androguard: maintainer/jar-edits/venv)"""
import hashlib, io, struct, sys, zipfile, zlib
from androguard.core.dex import DEX

CLS = 'Lcom/android/launcher3/taskbar/background/TransientTaskbarBlurBackgroundView;'
OLD = bytes.fromhex(  # units 25..57 of stock C.09
    '6e208f867800' '55677840' '39070700' '14079a99993e' '0174' '2805' '14079a99193e' '28fb'
    '1201' '1502803f' '1203' '77067e3e0000' '0a07' '59677240' '70109e860600' '6e10a50e0600' '0e00')

def new_tail(old):
    inv, iget = old[0:6], old[6:10]          # setBlurRadius, isThemeDark (keep the dex's own indices)
    tail = old[40:]                          # invoke-static/range .. return-void (from unit 45)
    return (bytes.fromhex('2e010002')        # 25 cmpg-float v1, v0, v2      (a vs 1.0)
            + bytes.fromhex('3b010300')      # 27 if-gez v1, +3 -> 30
            + bytes.fromhex('1207')          # 29 const/4 v7, 0               (radius 0)
            + inv + iget                     # 30 setBlurRadius(v7); 33 iget-boolean v7 isThemeDark
            + bytes.fromhex('39070600')      # 35 if-nez v7, +6 -> 41
            + bytes.fromhex('14049a99993e')  # 37 const v4, 0.3f
            + bytes.fromhex('2804')          # 40 goto +4 -> 44
            + bytes.fromhex('14049a99193e')  # 41 const v4, 0.15f
            + bytes.fromhex('1201')          # 44 const/4 v1, 0 (v2 = 1.0, v3 = 0 still set)
            + tail)                          # 45 mapBoundToRange .. 57 return-void

def patch_dex(d):
    dex = bytearray(d)
    ms = [m for c in DEX(bytes(dex)).get_classes() if c.get_name() == CLS for m in c.get_methods()
          if m.get_name() == 'onSetBackgroundAlpha']
    assert len(ms) == 1, f'onSetBackgroundAlpha found {len(ms)} times'
    co = ms[0].get_code()
    assert co.get_insns_size() == 58 and co.get_registers_size() == 9 and co.get_tries_size() == 0
    p = co.get_off() + 16 + 2 * 25
    cur = bytes(dex[p:p + len(OLD)])
    if cur == new_tail(OLD):
        sys.exit('already patched')
    assert cur == OLD, 'unexpected code (not stock C.09)'
    new = new_tail(OLD); assert len(new) == len(OLD)
    dex[p:p + len(new)] = new
    dex[12:32] = hashlib.sha1(dex[32:]).digest()
    dex[8:12] = struct.pack('<I', zlib.adler32(bytes(dex[12:])))
    return bytes(dex)

def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = [i for i in z.infolist() if i.filename.endswith('.dex') and CLS.encode() in z.read(i.filename)
            and any(c.get_name() == CLS for c in DEX(z.read(i.filename)).get_classes())]
    assert len(info) == 1 and info[0].compress_type == 0, [(i.filename, i.compress_type) for i in info]
    info = info[0]; lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    new = patch_dex(bytes(apk[off:off + info.file_size]))
    apk[off:off + len(new)] = new
    crc = zlib.crc32(new) & 0xffffffff
    struct.pack_into('<I', apk, lh + 14, crc)
    eocd = apk.rfind(b'PK\x05\x06'); p = struct.unpack_from('<I', apk, eocd + 16)[0]
    while apk[p:p + 4] == b'PK\x01\x02':
        fn, ex, cm = struct.unpack_from('<HHH', apk, p + 28)
        if struct.unpack_from('<I', apk, p + 42)[0] == lh:
            struct.pack_into('<I', apk, p + 16, crc); break
        p += 46 + fn + ex + cm
    else:
        raise SystemExit('central directory entry not found')
    open(dst, 'wb').write(apk)
    print(f'{info.filename}: Taskbar blur radius 0 while alpha < 1, crc32 {crc:08x}')

if __name__ == '__main__':
    if len(sys.argv) != 3: sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
