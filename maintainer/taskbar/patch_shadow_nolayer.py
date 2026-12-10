#!/usr/bin/env python3
"""Step d4 (BUGS 281): OplusLauncher TransientTaskbarBackgroundShadow without its forced hardware layer.

The constructor calls mHighlightStrokeDelegate.view.setLayerType(LAYER_TYPE_HARDWARE, null). The view draws a
33 px shadow round rect and clears its inside (BlendMode.CLEAR); while the taskbar background animates (app open/close,
stash) the layer content changes every frame, so HWUI renders the whole layer offscreen and composites it every frame.
const/4 pX, 0x2 -> 0x0 (LAYER_TYPE_NONE): drawn straight into the transparent Taskbar window.
In place in the stored dex (only dex checksum + zip CRCs change), like 7s/b3.
usage: patch_shadow_nolayer.py <OplusLauncher.apk> <out.apk>   (needs androguard: maintainer/jar-edits/venv)"""
import hashlib, io, struct, sys, zipfile, zlib
from androguard.core.dex import DEX

CLS = 'Lcom/android/launcher3/taskbar/background/TransientTaskbarBackgroundShadow;'

def patch_dex(d):
    dex = bytearray(d)
    ms = [m for c in DEX(bytes(dex)).get_classes() if c.get_name() == CLS for m in c.get_methods()
          if m.get_name() == '<init>' and m.get_descriptor().replace(' ', '') == '(Landroid/content/Context;Landroid/util/AttributeSet;II)V']
    assert len(ms) == 1, f'<init> found {len(ms)} times'
    m = ms[0]
    base = m.get_code().get_off() + 16
    ins, offs, o = list(m.get_instructions()), [], 0
    for x in ins:
        offs.append(base + o); o += x.get_length()
    sites = [i for i, x in enumerate(ins) if x.get_name() == 'invoke-virtual' and 'setLayerType' in x.get_output()]
    assert len(sites) == 1, sites
    i = sites[0]
    reg = ins[i].get_output().split(',')[1].strip()          # layer type register
    j = i - 1
    while not (ins[j].get_name() == 'const/4' and ins[j].get_output().startswith(reg + ',')):
        j -= 1
    p = offs[j]
    assert dex[p] == 0x12, hex(dex[p])
    if dex[p + 1] >> 4 == 0:
        sys.exit('already patched')
    assert dex[p + 1] >> 4 == 2, f'layer type {dex[p + 1] >> 4}, expected 2 (HARDWARE)'
    dex[p + 1] &= 0x0f                                          # const/4 reg, 0x0
    dex[12:32] = hashlib.sha1(dex[32:]).digest()
    dex[8:12] = struct.pack('<I', zlib.adler32(bytes(dex[12:])))
    return bytes(dex)

def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = [i for i in z.infolist() if i.filename.endswith('.dex') and CLS.encode() in z.read(i.filename)
            and any(c.get_name() == CLS for c in DEX(z.read(i.filename)).get_classes())]   # the dex that defines it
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
    print(f'{info.filename}: TransientTaskbarBackgroundShadow layer HARDWARE -> NONE, crc32 {crc:08x}')

if __name__ == '__main__':
    if len(sys.argv) != 3: sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
