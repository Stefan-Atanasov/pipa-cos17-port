#!/usr/bin/env python3
"""Patch OPPO OShare so that tablet -> phone sharing works without the interconnect (BUGS-TODO 53).

Without the interconnect, OShare checks the receiver over BLE: com.oplus.oshare.utils.b0.y(info, sign, salt, ...)
(c0.y on C.09; the patch finds the class by the method and its log tag)
asks the TEE (ICryptoeng, "GukManager") for a key that only genuine OPPO TEEs can derive, and compares an HMAC.
pipa has no such TEE app (our CryptoEngShim cannot know the OPPO secret), so the call throws
TAInterfaceException, y() returns false, and OShare shows "Recipient's transfer channel occupied".

This patch changes only the exception path of y(): the catch block starts with "move-exception p0"; it becomes
"const/4 vR, 0x1", where vR is the register of the final "return vR" (v0 on C.06/C.07, v1 on C.09), so y() returns
true. The handler address comes from the try table. The log call in the catch block stays (p0
still holds a String or byte[]). A real answer from a TEE (match or mismatch) is not changed.
Cost: the tablet no longer checks that the receiver is a genuine OPPO device. The transfer itself stays encrypted.

Usage (plain python3):
    patch_oshare.py <OShare.apk in> <OShare.apk out>
In place, same size, in the stored dex; only the zip CRCs change and OPPO's signature block stays (as
ipe-fluid/patch_ipemanager.py, whose Dex reader this uses). Stops if the code is not exactly as expected.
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

PKG = 'Lcom/oplus/oshare/utils/'     # y() was in b0 on C.06/C.07, in c0 on C.09
SIG = '(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Z'
TAG = 'EncryptOrDecryptUtil'


def sleb(b, o):
    r = s = 0
    while True:
        x = b[o]; o += 1
        r |= (x & 0x7f) << s; s += 7
        if x < 0x80:
            if x & 0x40:
                r -= 1 << s
            return r, o


def find_y(d):
    """(class, code offset) of the one utils class method y(SIG) whose code loads TAG; None if not in this dex."""
    try:
        s_tag = d.find_string(TAG)
    except SystemExit:
        return None
    hits = []
    for i in range(d.met_n):
        c, p, n = struct.unpack_from('<HHI', d.b, d.met_o + 8 * i)
        cls = d.type(c)
        if not cls.startswith(PKG) or d.string(n) != 'y' or d.proto(p) != SIG:
            continue
        try:
            co = d.code_off(cls, 'y', SIG)
        except SystemExit:
            continue                        # only referenced here, the code is in another dex
        insns = struct.unpack_from('<I', d.b, co + 12)[0]
        code = bytes(d.b[co + 16:co + 16 + 2 * insns])
        if any(code[k] == 0x1a and struct.unpack_from('<H', code, k + 2)[0] == s_tag for k in range(0, len(code) - 3, 2)):
            hits.append((cls, co))
    assert len(hits) <= 1, f'y() with {TAG} in {len(hits)} classes'
    return hits[0] if hits else None


def patch_dex(data):
    d = Dex(data)
    r = find_y(d)
    assert r, f'no {PKG}*.y{SIG} with {TAG}'
    cls, co = r
    regs, ins_n, outs, tries, _, insns = struct.unpack_from('<4HII', d.b, co)
    assert ins_n == 4 and tries == 1, (regs, ins_n, tries)              # 4 params, one try block
    start = co + 16
    code = bytes(d.b[start:start + 2 * insns])
    # result register R: the method ends with "return vR" and sets "const/4 vR, 0x0" in its first instructions
    assert code[-2] == 0x0f, 'method does not end with return'
    R = code[-1]
    assert R < 16 and bytes([0x12, R]) in [code[k:k + 2] for k in range(0, 12, 2)], f'no const/4 v{R}, 0x0 at the start'
    # the catch handler address from the try table
    t = start + 2 * insns + (2 if insns % 2 else 0)
    _, _, h_off = struct.unpack_from('<IHH', d.b, t)
    hl = t + 8
    _, o = _ipe.uleb(d.b, hl)                   # handler list size
    o = hl + h_off
    size, o = sleb(d.b, o)
    assert size == 1, f'catch handler size {size} (want one typed catch)'
    _, o = _ipe.uleb(d.b, o)                    # type
    addr, o = _ipe.uleb(d.b, o)
    a = 2 * addr
    assert code[a] == 0x0d, f'catch does not start with move-exception ({code[a:a + 2].hex()})'
    d.b[start + a:start + a + 2] = bytes([0x12, 0x10 | R])               # const/4 vR, 0x1
    d.fix_header()
    print(f'{cls}y() code at 0x{co:x}: catch at 0x{start + a:x}: move-exception -> const/4 v{R}, 0x1')
    return bytes(d.b)


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = None
    for i in z.infolist():
        if i.filename.endswith('.dex') and i.compress_type == 0 and TAG.encode() in z.read(i.filename):
            if not find_y(Dex(z.read(i.filename))):
                continue
            assert info is None, 'y() code in two dex files'
            info = i
    assert info, 'no stored dex with the y() TEE check'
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
        raise SystemExit('central directory entry not found')
    open(dst, 'wb').write(apk)
    print(f'{info.filename}: patched in place, crc32 {crc:08x}')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
