#!/usr/bin/env python3
"""BUGS 246 (step b3): Recents with a floating window at the port's animation level 3 (C.09 launcher).

OplusLauncher picks between two swipe-to-Recents implementations with one static ()Z switch (xy.s0() on C.09):
the animation engine (SwipeToRecentAnimRunner -> OplusLauncherAppTransitionHelper.createToRecentsAnimRecord), or
the older animateToProgress path. The switch is false when persist.sys.oplus.anim_level is 3 or 4 (a tiny static
()Z helper, ii.g() on C.09: he8.h(4) || he8.h(3)). Only the engine path knows the tablet panorama layout: it ends the
floating windows' animation with AnimationFlag.SWIPE_TO_TILE, so the launcher finishes the transition with
TYPE_ENTER_TILE and system_server keeps each floating window as a card in Recents. The old path leaves the flag at
SWIPE_TO_DRAG (finish type TYPE_KEEP_STATE_SAME): system_server puts the window back at its floating position, on
top of Recents and over its own card. OPPO ships tablet panorama only on level 1/2 devices; the port runs level 3
(KNOWN-ISSUES "Fewer effects") with panorama (9v/9w), a mix OPPO never ships. Live test 2026-12-02: level 2 OK,
level 3 broken; this patch makes the switch ignore the level (the call becomes "false"), as on stock panorama
tablets. Every other level-3 reduction (blur, wallpaper zoom, one-shot, window limit) uses its own checks.

The switch is found by structure: the only static ()Z method that calls both the level helper and
DisplayController.hasNavigationBar(). The level helper is found by its body. In that method
"invoke-static {}, helper; move-result vA" becomes "const/4 vA, 0; nop; nop; nop" (same size, in place: only the dex
checksum/SHA-1 and the zip CRCs change, OPPO's signature block stays, as in patch_panorama_ram_apk.py).
usage: patch_recents_engine.py <OplusLauncher.apk> <out.apk>   (needs androguard: jar-edits/venv)"""
import hashlib, io, struct, sys, zipfile, zlib
from loguru import logger
from androguard.core.dex import DEX

logger.remove()
NAV = 'Lcom/android/launcher3/util/DisplayController;->hasNavigationBar()Z'


def level_helpers(dex):
    """static ()Z bodies: const/4 v0,4; invoke-static h(I)Z; move-result; if-nez; const/4 v0,3; invoke-static h(I)Z;
    move-result; if-eqz; goto; const/4 0; return; const/4 1; return  ->  'Lcls;->name()Z'"""
    out = []
    for c in dex.get_classes():
        for m in c.get_methods():
            if m.get_descriptor() != '()Z' or not m.get_code() or not (m.get_access_flags() & 0x8):
                continue
            ins = [(i.get_name(), i.get_output()) for i in m.get_instructions()]
            names = [n for n, _ in ins]
            if names != ['const/4', 'invoke-static', 'move-result', 'if-nez', 'const/4', 'invoke-static', 'move-result',
                         'if-eqz', 'goto', 'const/4', 'return', 'const/4', 'return']:
                continue
            if not (ins[0][1].endswith(', 4') and ins[4][1].endswith(', 3') and ins[1][1].endswith('(I)Z')
                    and ins[1][1].split(', ', 1)[1] == ins[5][1].split(', ', 1)[1]):
                continue
            out.append(f'{c.get_name()}->{m.get_name()}()Z')
    return out


def find_sites(dexes, helpers):
    sites = []
    for fn, data in dexes:
        d = DEX(data)
        for c in d.get_classes():
            for m in c.get_methods():
                if m.get_descriptor() != '()Z' or not m.get_code() or not (m.get_access_flags() & 0x8):
                    continue
                ins = list(m.get_instructions())
                outs = [i.get_output() for i in ins]
                if not any(o.endswith(NAV) for o in outs):
                    continue
                a = m.get_code().get_off() + 16
                off = 0
                for k, i in enumerate(ins):
                    if i.get_name() == 'invoke-static' and any(i.get_output() == h for h in helpers) \
                            and k + 1 < len(ins) and ins[k + 1].get_name() == 'move-result':
                        reg = int(ins[k + 1].get_output().lstrip('v'))
                        sites.append((fn, a + off, reg, f'{c.get_name()}->{m.get_name()}()Z'))
                    off += i.get_length()
    return sites


def put_dex(apk, info, data):
    lh = info.header_offset
    assert apk[lh:lh + 4] == b'PK\x03\x04'
    n, x = struct.unpack_from('<HH', apk, lh + 26)
    off = lh + 30 + n + x
    apk[off:off + len(data)] = data
    crc = zlib.crc32(data) & 0xffffffff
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
    infos = {i.filename: i for i in z.infolist() if i.filename.endswith('.dex')}
    assert all(i.compress_type == 0 for i in infos.values()), 'compressed dex (expected stored)'
    dexes = [(fn, z.read(fn)) for fn in sorted(infos)]
    helpers = [h for _, data in dexes for h in level_helpers(DEX(data))]
    assert len(helpers) == 1, f'anim level 3/4 helper: {helpers} (want 1)'
    sites = find_sites(dexes, helpers)
    assert len(sites) == 1, f'Recents engine switch (calls {helpers[0]} + hasNavigationBar): {sites} (want 1)'
    fn, o, reg, who = sites[0]
    data = bytearray(dict(dexes)[fn])
    assert data[o] == 0x71 and data[o + 1] == 0x00 and data[o + 6] == 0x0a and data[o + 7] == reg, \
        f'{who}: unexpected bytes {data[o:o + 8].hex()}'
    data[o:o + 8] = bytes([0x12, reg, 0, 0, 0, 0, 0, 0])   # const/4 vA, 0; nop x3
    data[12:32] = hashlib.sha1(data[32:]).digest()
    data[8:12] = struct.pack('<I', zlib.adler32(bytes(data[12:])))
    crc = put_dex(apk, infos[fn], bytes(data))
    print(f'{fn}: {who} ignores the anim level ({helpers[0]} -> false) at 0x{o:x} (in place, crc32 {crc:08x})')
    open(dst, 'wb').write(apk)


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
