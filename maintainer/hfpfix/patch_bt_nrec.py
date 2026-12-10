#!/usr/bin/env python3
"""BT calls through O+ Connect / plain HFP (iPhone): the far end hears an echo of itself (BUGS 294, 2026-12-10).

   python3 -I patch_bt_nrec.py in/Bluetooth.apk out/Bluetooth.apk

The tablet is the hands-free unit (HeadsetClientStateMachine). On connect, AOSP sends AT+NREC=0 when the phone
supports echo cancelling/noise reduction ("the hands-free unit cancels the echo itself, switch yours off").
Our HFP audio is a DSP loopback (step d8: mic -> SLIMBUS_7_RX, SLIM_7_TX -> speaker): it never passes the audio
HAL, so neither the DSP EC (does not work on pipa, BUGS 27) nor our software AEC (aecshim, step 5w) sees it.
With NREC=0 nobody cancels the speaker sound the tablet mic picks up. Without it the phone keeps its own EC/NR on
(as with any simple car kit or headset).
Edit: in HeadsetClientStateMachine$Connecting `and-int/2addr v2, v4 / if-ne v2, v4, :cond_ad` (peer feature
ECNR set -> send NREC) the if-ne becomes `goto/16 :cond_ad` (same target, same size), so AT+NREC is never sent.
The dex is changed in place (stored entry); only the dex checksum/SHA-1 and the zip CRCs change, the signing block
stays (docs/GOTCHAS.md "Patching a system app"). Any count other than one match aborts (another Bluetooth version).
"""
import hashlib, io, struct, sys, zipfile, zlib

OLD = bytes.fromhex('b542 33422200 7110')
NEW = bytes.fromhex('b542 29002200 7110')
CLS = b'Failed to send NREC'


def patch_dex(d):
    d = bytearray(d)
    n = d.count(OLD)
    if n != 1:
        sys.exit(f'pattern found {n} times (expected 1): other Bluetooth version, check the method by hand')
    o = d.find(OLD)
    d[o:o + len(OLD)] = NEW
    d[12:32] = hashlib.sha1(d[32:]).digest()
    struct.pack_into('<I', d, 8, zlib.adler32(bytes(d[12:])) & 0xffffffff)
    print(f'patched at dex offset {o + 2:#x}')
    return bytes(d)


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    # the dex with the HeadsetClientStateMachine NREC code holds the pattern
    hits = [i for i in z.infolist() if i.filename.endswith('.dex') and CLS in z.read(i.filename)
            and OLD in z.read(i.filename)]
    if len(hits) != 1:
        sys.exit(f'{len(hits)} dex files with the NREC code and the pattern (expected 1)')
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
