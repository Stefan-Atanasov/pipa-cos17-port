#!/usr/bin/env python3
"""BUGS-TODO 49 (step 4e): Circle to Search on a long press of the gesture bar in the ColorOS CN launcher.

OplusLauncher has Circle to Search (navigation handle long press, Settings "circle_to_search_enable_navi"), but
FeatureOption.isSupportCircleToSearch is `isExp && hasSystemFeature("com.google.android.feature.CONTEXTUAL_SEARCH")`;
isExp is false on the CN donor. This patch removes only the isExp test there and in
OplusHideNavHandleController.isSupportCircleToSearchHandle (the gesture-bar path; if-eqz -> 2 nops, same size);
the feature test stays (step 4e adds the feature). The dex is stored, so it is patched in place: only the zip CRCs
change, OPPO's platform signature block stays (Android does not verify system APKs at boot).

Sites (found by structure, not by name, since C.09 obfuscates FeatureOption: C.06/C.07 had the lambda
FeatureOption.isSupportCircleToSearch_delegate$lambda$10, C.09 a merged Function0 switch class):
  1. OplusHideNavHandleController$INSTANCE.isSupportCircleToSearchHandle()Z starts with
     "sget-boolean v0, <isExp>; if-eqz v0". Its field is the isExp field (class + name).
  2. The one "sget-boolean vX, <isExp>; if-eqz vX" that comes right before
     "const-string vY, com.google.android.feature.CONTEXTUAL_SEARCH" (within 0x30 bytes), in any dex.
usage: patch_launcher_cts.py <OplusLauncher.apk> <out.apk>   (needs androguard: maintainer/jar-edits/venv)"""
import hashlib, io, struct, sys, zipfile, zlib
from androguard.core.dex import DEX

HANDLE = ('Lcom/android/launcher3/circlesearch/OplusHideNavHandleController$INSTANCE;', 'isSupportCircleToSearchHandle')
FEATURE = 'com.google.android.feature.CONTEXTUAL_SEARCH'


def uleb(b, o):
    r = s = 0
    while True:
        x = b[o]; o += 1
        r |= (x & 0x7f) << s; s += 7
        if x < 0x80:
            return r, o


class Ids:
    """Minimal dex id tables: strings, types, fields."""
    def __init__(self, d):
        self.d = d
        self.str_n, self.str_o, self.typ_n, self.typ_o = struct.unpack_from('<4I', d, 0x38)
        self.fld_n, self.fld_o = struct.unpack_from('<2I', d, 0x50)
        self.data_o = struct.unpack_from('<I', d, 0x6c)[0]

    def string(self, i):
        off = struct.unpack_from('<I', self.d, self.str_o + 4 * i)[0]
        _, o = uleb(self.d, off)
        return bytes(self.d[o:self.d.index(0, o)]).decode('utf-8', 'replace')

    def find_string(self, s):
        lo, hi = 0, self.str_n - 1          # string ids are sorted
        while lo <= hi:
            m = (lo + hi) // 2
            v = self.string(m)
            if v == s:
                return m
            if v.encode() < s.encode():
                lo = m + 1
            else:
                hi = m - 1
        return None

    def field(self, i):
        c, _, n = struct.unpack_from('<HHI', self.d, self.fld_o + 8 * i)
        return self.string(struct.unpack_from('<I', self.d, self.typ_o + 4 * c)[0]), self.string(n)


def fix(dex):
    dex[12:32] = hashlib.sha1(dex[32:]).digest()
    dex[8:12] = struct.pack('<I', zlib.adler32(bytes(dex[12:])))


def patch_handle(dex):
    """Site 1. Returns (isExp field (class, name), patched offset) or None when the class is not in this dex."""
    for c in DEX(bytes(dex)).get_classes():
        if c.get_name() != HANDLE[0]:
            continue
        ms = [m for m in c.get_methods() if m.get_name() == HANDLE[1] and m.get_descriptor() == '()Z']
        assert len(ms) == 1, f'{HANDLE[1]} found {len(ms)} times'
        ins = ms[0].get_code().get_off() + 16
        assert dex[ins] == 0x63 and dex[ins + 1] == 0x00, (HANDLE[1], dex[ins:ins + 8].hex())  # sget-boolean v0
        if dex[ins + 4:ins + 8] == b'\0\0\0\0':
            sys.exit(f'{HANDLE[1]}: already patched')
        assert dex[ins + 4] == 0x38 and dex[ins + 5] == 0x00, (HANDLE[1], dex[ins:ins + 8].hex())  # if-eqz v0
        f = Ids(dex).field(struct.unpack_from('<H', dex, ins + 2)[0])
        dex[ins + 4:ins + 8] = b'\0\0\0\0'          # nop; nop
        return f, ins + 4
    return None


def feature_sites(dex, isexp):
    """Site 2 candidates in this dex: offsets of the if-eqz to nop."""
    ids = Ids(dex)
    si = ids.find_string(FEATURE)
    if si is None or si > 0xffff:
        return []
    hits = []
    pat = bytes([0x1a]), struct.pack('<H', si)
    o = ids.data_o
    while True:
        o = dex.find(pat[1], o)
        if o < 0:
            break
        if o >= 2 and dex[o - 2] == 0x1a and (o - 2) % 2 == 0:
            cs = o - 2                                   # const-string vY, FEATURE
            for b in range(cs - 6, max(cs - 0x30, 0), -2):
                # sget-boolean vX, field ; if-eqz vX, +off  (vX < 16)
                if dex[b] == 0x63 and dex[b + 1] & 0xf0 == 0 and dex[b + 4] == 0x38 and dex[b + 5] == dex[b + 1]:
                    if ids.field(struct.unpack_from('<H', dex, b + 2)[0]) == isexp:
                        hits.append(b + 4)
                        break
        o += 1
    return hits


def write_dex(apk, info, new):
    lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    assert len(new) == info.file_size
    apk[off:off + len(new)] = new
    crc = zlib.crc32(new) & 0xffffffff
    struct.pack_into('<I', apk, lh + 14, crc)
    eocd = apk.rfind(b'PK\x05\x06')
    p = struct.unpack_from('<I', apk, eocd + 16)[0]
    while apk[p:p + 4] == b'PK\x01\x02':
        fn, ex, cm = struct.unpack_from('<HHH', apk, p + 28)
        if struct.unpack_from('<I', apk, p + 42)[0] == lh:
            struct.pack_into('<I', apk, p + 16, crc)
            return crc
        p += 46 + fn + ex + cm
    raise SystemExit('central directory entry not found')


def main(src, dst):
    apk = bytearray(open(src, 'rb').read())
    z = zipfile.ZipFile(io.BytesIO(apk))
    dexes = [(i, bytearray(z.read(i.filename))) for i in z.infolist()
             if i.filename.endswith('.dex') and i.compress_type == 0]
    isexp, changed = None, set()
    for info, d in dexes:
        if HANDLE[0][1:-1].encode() in d:
            r = patch_handle(d)
            if r:
                assert isexp is None, 'handle class in two dexes'
                isexp = r[0]; changed.add(info.filename)
                print(f'{info.filename}: {HANDLE[1]} if-eqz at 0x{r[1]:x} -> nop nop (isExp = {isexp[0]}->{isexp[1]})')
    assert isexp, f'not found: {HANDLE}'
    sites = []
    for info, d in dexes:
        for o in feature_sites(d, isexp):
            sites.append((info, d, o))
    assert len(sites) == 1, f'isExp test before {FEATURE}: {len(sites)} sites (need exactly 1)'
    info, d, o = sites[0]
    d[o:o + 4] = b'\0\0\0\0'
    changed.add(info.filename)
    print(f'{info.filename}: isExp test before {FEATURE} at 0x{o:x} -> nop nop')
    for info, d in dexes:
        if info.filename in changed:
            fix(d)
            print(f'{info.filename}: crc32 {write_dex(apk, info, bytes(d)):08x}')
    open(dst, 'wb').write(apk)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
