#!/usr/bin/env python3
"""Fluid Cloud capsule on the left of the status bar, next to the clock (user wish 2026-12-17, like HyperOS 3 / One UI).

SystemUIPlugin res/xO.xml (seedling capsule layout): CapsuleContainer (wrap_content) sits in CapsuleContainerRoot
(FrameLayout, match_parent) with layout_gravity center (0x11) and paddingStart/End 15px. CapsuleContainer.onMeasure
makes its width content + paddingLeft + paddingRight and onLayout centres the capsule in it, so with equal paddings P
the capsule starts P from the container's left edge. Patch (binary XML, same size):
    layout_gravity 0x11 (center)          -> 0x13 (left | center_vertical)
    paddingStart/End 15px                 -> PAD dp (both, so the capsule stays centred inside the container)
xO.xml is deflated (with a data descriptor): re-deflated in place like themestore/patch_region.py's replace_entry
(padded local extra field, every later zip offset unchanged, descriptor + central directory updated, OPPO's signing block stays; Android reads only the certificate of a system APK).
Usage: patch_capsule_left.py IN.apk OUT.apk [PAD_DP]
"""
import io, os, struct, sys, zipfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'themestore'))
from patch_region import deflate  # noqa: E402
import zlib  # noqa: E402

ENTRY = 'res/xO.xml'
# Res_value: size 8, res0 0, dataType, data (little endian)
GRAVITY_OLD = struct.pack('<HBBI', 8, 0, 0x11, 0x11)
PAD_OLD = struct.pack('<HBBI', 8, 0, 0x05, (15 << 8) | 0)      # 15px


def patch_xml(x, pad_dp):
    assert b'C\x00a\x00p\x00s\x00u\x00l\x00e\x00C\x00o\x00n\x00t\x00a\x00i\x00n\x00e\x00r\x00' in x or b'CapsuleContainer' in x, 'not the capsule layout'
    if x.count(GRAVITY_OLD) != 1:
        sys.exit(f'layout_gravity center found {x.count(GRAVITY_OLD)} times (expected 1)')
    if x.count(PAD_OLD) != 2:
        sys.exit(f'15px padding found {x.count(PAD_OLD)} times (expected 2)')
    x = x.replace(GRAVITY_OLD, struct.pack('<HBBI', 8, 0, 0x11, 0x13))
    x = x.replace(PAD_OLD, struct.pack('<HBBI', 8, 0, 0x05, (pad_dp << 8) | 1))   # COMPLEX_UNIT_DIP
    return x


def replace_entry(apk, info, new):
    """Deflated entry in place (themestore replace_entry + data descriptor): same local header position, same end."""
    assert info.compress_type == zipfile.ZIP_DEFLATED
    lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    end = off + info.compress_size
    comp = deflate(new, info.compress_size)
    pad = info.compress_size - len(comp)
    crc = zlib.crc32(new) & 0xffffffff
    if pad:
        ext = bytes(apk[lh + 30 + n:off]) + struct.pack('<HH', 0xd935, pad - 4) + b'\0' * (pad - 4)
        struct.pack_into('<H', apk, lh + 28, x + pad)
        apk[lh + 30 + n:end] = ext + comp
    else:
        apk[off:end] = comp
    if info.flag_bits & 0x8:
        d = end + (4 if apk[end:end + 4] == b'PK\x07\x08' else 0)
        old = struct.unpack_from('<III', apk, d)
        assert old == (info.CRC, info.compress_size, info.file_size), f'data descriptor {old}'
        struct.pack_into('<III', apk, d, crc, len(comp), len(new))
    else:
        struct.pack_into('<III', apk, lh + 14, crc, len(comp), len(new))
    eocd = apk.rfind(b'PK\x05\x06')
    p = struct.unpack_from('<I', apk, eocd + 16)[0]
    while apk[p:p + 4] == b'PK\x01\x02':
        fn, ex, cm = struct.unpack_from('<HHH', apk, p + 28)
        if struct.unpack_from('<I', apk, p + 42)[0] == lh:
            struct.pack_into('<III', apk, p + 16, crc, len(comp), len(new))
            break
        p += 46 + fn + ex + cm
    else:
        raise SystemExit('central directory entry not found')
    print(f'{info.filename}: patched, crc32 {crc:08x}, deflate {len(comp)} + pad {pad}')


def main(src, dst, pad_dp):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = z.getinfo(ENTRY)
    new = patch_xml(z.read(ENTRY), pad_dp)
    replace_entry(apk, info, new)
    open(dst, 'wb').write(apk)
    zipfile.ZipFile(dst).testzip()


if __name__ == '__main__':
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) == 4 else 72)
