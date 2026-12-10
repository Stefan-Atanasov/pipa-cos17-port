#!/usr/bin/env python3
"""Contacts: no StackOverflowError at boot in the OPPO AI-unit library (step d10, BUGS 288).
OPPO Contacts (com.android.contacts, /my_stock/priv-app/Contacts) starts a "preInflate" thread at process start.
It reads the float setting DarkMode_BackgroundMaxL_System through SettingsApiImpl ls6.e(Context, int, String, float).
When the application context is not ready yet, ls6.e returns -1.0f. NightModeUtils (c85) uses -1.0f as "not loaded":
c85.n() stores it, c85.f() -> h() -> g() sees -1.0f and calls n() again -> endless recursion, StackOverflowError
(seen on every v12 boot, background only; opening Contacts later works).
The patch makes ls6.e return the caller's default value (here 0.0 = stock level) instead of -1.0f:
    const/high16 v1, 0xbf80 (-1.0f)   15 01 80 bf   ->   move v1, v7 (default) ; nop   01 71 00 00
Same size, in the stored dex; only the zip CRCs change and OPPO's signature block stays (as wallpapers/patch_blur_entry.py).
Normal reads (context ready) are not changed. Stops if the code is not exactly as expected.
Usage (plain python3): patch_settings_default.py <Contacts.apk in> <Contacts.apk out>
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

CLS = 'Lcom/oplus/aiunit/vision/ls6;'
SIG = '(Landroid/content/Context;ILjava/lang/String;F)F'
# new-instance v0 FloatRef ; invoke-direct <init> ; then the const we change, then iput v1 -> element
OLD = bytes.fromhex('15 01 80 bf')


def site(d):
    try:
        co = d.code_off(CLS, 'e', SIG)
    except SystemExit:
        return None
    if not co:
        return None
    regs, ins = struct.unpack_from('<HH', d.b, co)
    if (regs, ins) != (8, 5):
        return None
    i = co + 16 + 10                     # after new-instance (2 units) + invoke-direct (3 units)
    if bytes(d.b[i:i + 4]) != OLD or d.b[i + 4] != 0x59:   # iput v1, v0, FloatRef.element follows
        return None
    return i


def patch_dex(data):
    d = Dex(data)
    i = site(d)
    assert i is not None, 'ls6.e: code not as expected'
    d.b[i:i + 4] = bytes.fromhex('01 71 00 00')         # move v1, v7 ; nop
    d.fix_header()
    print(f'ls6.e at 0x{i:x}: const/high16 v1, -1.0f -> move v1, v7 (default); nop')
    return bytes(d.b)


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    info = None
    for i in z.infolist():
        if i.filename.endswith('.dex') and site(Dex(z.read(i.filename))) is not None:
            assert info is None, 'ls6.e in two dex files'
            info = i
    assert info, 'no dex with ls6.e as expected'
    assert info.compress_type == 0, f'{info.filename} is deflated (needs a stored dex)'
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
    zipfile.ZipFile(dst).testzip()
    print(f'{info.filename}: patched, crc32 {crc:08x}')


if __name__ == '__main__':
    main(*sys.argv[1:3])
