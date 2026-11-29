#!/usr/bin/env python3
"""Mark <uses-library android:name=LIB> as android:required="false" in a binary AndroidManifest.xml.
Copies the 'required' attribute bytes from another uses-library that already has required=false.
Usage: axml_optlib.py in.xml out.xml LIB"""
import struct, sys

src, dst, lib = sys.argv[1], sys.argv[2], sys.argv[3]
b = bytearray(open(src, 'rb').read())
assert struct.unpack_from('<HHI', b, 0)[0] == 0x0003

# string pool
off = 8
t, hs, sz = struct.unpack_from('<HHI', b, off)
assert t == 0x0001
cnt, scnt, flags, sstart, _ = struct.unpack_from('<IIIII', b, off + 8)
utf8 = bool(flags & 0x100)
offs = struct.unpack_from('<%dI' % cnt, b, off + hs)
strs = []
for o in offs:
    p = off + sstart + o
    if utf8:
        n = b[p]; p += 1
        if n & 0x80: p += 1
        n = b[p]; p += 1
        if n & 0x80: n = ((n & 0x7f) << 8) | b[p]; p += 1
        strs.append(b[p:p + n].decode('utf-8', 'replace'))
    else:
        n = struct.unpack_from('<H', b, p)[0]; p += 2
        if n & 0x8000: n = ((n & 0x7fff) << 16) | struct.unpack_from('<H', b, p)[0]; p += 2
        strs.append(b[p:p + 2 * n].decode('utf-16le', 'replace'))
off += sz
t, hs, sz = struct.unpack_from('<HHI', b, off)
assert t == 0x0180
resmap = struct.unpack_from('<%dI' % ((sz - 8) // 4), b, off + 8)
off += sz

RID_NAME, RID_REQUIRED = 0x01010003, 0x0101028e
def rid(i): return resmap[i] if i < len(resmap) else 0

elems, req_attr = [], None
p = off
while p < len(b):
    t, hs, sz = struct.unpack_from('<HHI', b, p)
    if t == 0x0102:
        name = struct.unpack_from('<I', b, p + 20)[0]
        astart, asize, acnt = struct.unpack_from('<HHH', b, p + 24)
        if strs[name] == 'uses-library':
            attrs = [bytes(b[p + 16 + astart + i * asize: p + 16 + astart + (i + 1) * asize]) for i in range(acnt)]
            libname = req = None
            for a in attrs:
                an, raw = struct.unpack_from('<II', a, 4)
                if rid(an) == RID_NAME: libname = strs[raw] if raw != 0xffffffff else strs[struct.unpack_from('<I', a, 16)[0]]
                if rid(an) == RID_REQUIRED: req = a
            if req is not None and struct.unpack_from('<I', req, 16)[0] == 0: req_attr = req
            elems.append((p, libname, req, astart, asize, acnt))
    p += sz

assert req_attr, 'no uses-library with required=false to copy from'
target = [e for e in elems if e[1] == lib]
assert len(target) == 1, target
p, _, req, astart, asize, acnt = target[0]
assert req is None, 'already has required'
# insert after the attribute with the highest resource id below RID_REQUIRED (attributes sorted by id)
ins = 0
for i in range(acnt):
    an = struct.unpack_from('<I', b, p + 16 + astart + i * asize + 4)[0]
    if rid(an) and rid(an) < RID_REQUIRED: ins = i + 1
q = p + 16 + astart + ins * asize
b[q:q] = req_attr
struct.pack_into('<I', b, p + 4, struct.unpack_from('<I', b, p + 4)[0] + asize)
struct.pack_into('<H', b, p + 28, acnt + 1)
# id/class/style attribute indexes (1-based) shift if they sit at or after the insertion point
for k in (30, 32, 34):
    v = struct.unpack_from('<H', b, p + k)[0]
    if v and v - 1 >= ins: struct.pack_into('<H', b, p + k, v + 1)
struct.pack_into('<I', b, 4, len(b))
open(dst, 'wb').write(b)
print('ok: %s required=false (attr %d of %d)' % (lib, ins, acnt + 1))
