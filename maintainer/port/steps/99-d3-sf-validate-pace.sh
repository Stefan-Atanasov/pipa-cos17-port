#!/bin/sh
# Step d3 (BUGS 280, 2026-12-09): SurfaceFlinger holds device-composited frames until their earliest present time, as
# AOSP does for a composer without ExpectedPresentTime (one refresh early after idle otherwise).
#
# * Slow single opens on pt215/pt216 had a real one-refresh repeat in ~every open (present fences: 0.95-1.05 per open;
#   came with d1's -5 ms SF budget). After an idle stretch, device-only (HWC) frames went out through presentOrValidate
#   right away, one refresh before their target; the first GPU frame then landed on time = a 2-refresh gap.
# * Cause, disassembly of OPLUS /system/bin/surfaceflinger (C.09, md5 29b9536c): HWComposer::getDeviceCompositionChanges
#   (0x2fc290) drops the earliestPresentTime / client-composition arguments and ALWAYS calls hwcDisplay->presentOrValidate
#   (vtable +0x118). AOSP skips validate only when now >= earliestPresentTime; this HIDL 2.4 composer has no
#   ExpectedPresentTime, so it presents at once. debug.sf.hwc.min.duration and debug.sf.unipresent.async do not reach it.
# * Patch (AOSP condition, 9 words): keep the entry time (systemTime, already read for OPLUS's ept trace) in x28 (first
#   used at 0x2fc76c, callee-saved), skip OPLUS's ept trace-instant block and use its slots: now >= expected - frame
#   period -> presentOrValidate (+0x118) as before, else validate (+0x110, same first 4 arguments, state stays -1 =
#   "validate ran") -> SF waits for the earliest present time, then presents.
# * Live A/B on pt216 (bind mount, framework restart + warm-up per config, present-fence metric): slow opens real
#   repeats 0.95/0.95 -> 0.20/0.15 per open (closes 0.05-0.10 both); rapid open/close 0.03/0.08, 0.17/0.03, 0.08/0.06,
#   0.31/0.17 vs stock 0.25/0.12, 0.19/0.08, 0.14/0.08, 0.17/0.00. Variant "validate always" (one word) was worse (every
#   frame paid a full composer ValidateDisplay, ~0.55 ms).
# Rollback: drop this step (stock binary). Other donor binary: the md5 check stops the build; find the call again.
set -eu
. "$PORT/lib.sh"
STEP=d3
SF=$T/system/system/bin/surfaceflinger
[ -f "$SF" ] || die "no $SF"
python3 -I - "$SF" "$R/surfaceflinger.d3" <<'PY'
import hashlib, struct, sys
src, out = sys.argv[1], sys.argv[2]
b = bytearray(open(src, 'rb').read())
md5 = hashlib.md5(b).hexdigest()
assert md5 == '29b9536c36f5caebbcf97d3a82f4b7c7', 'surfaceflinger md5 %s: not the C.09 binary, find the call again (BUGS 280)' % md5
phoff, = struct.unpack_from('<Q', b, 0x20)
phentsize, phnum = struct.unpack_from('<HH', b, 0x36)
def off(va):
    for i in range(phnum):
        p = phoff + i * phentsize
        ptype, _, poff, pva, _, pfs = struct.unpack_from('<IIQQQQ', b, p)
        if ptype == 1 and pva <= va < pva + pfs:
            return poff + va - pva
    raise SystemExit('va %x not in a LOAD segment' % va)
# va: (stock word, new word)
P = {0x2fc2e8: (0x910043f7, 0xaa0203fc),   # add x23, sp, #0x10   -> mov x28, x2   (x2 = systemTime at entry)
     0x2fc2f0: (0x394043f8, 0x14000009),   # ldrb w24, [sp, #0x10] -> b 0x2fc314  (skip OPLUS ept trace instant)
     0x2fc2f4: (None, 0xf9408909),         # ldr x9, [x8, #0x110]   validate
     0x2fc2f8: (None, 0xf9408d08),         # ldr x8, [x8, #0x118]   presentOrValidate
     0x2fc2fc: (None, 0xcb1402aa),         # sub x10, x21, x20      expected present - frame period
     0x2fc300: (None, 0xeb0a039f),         # cmp x28, x10
     0x2fc304: (None, 0x9a89a108),         # csel x8, x8, x9, ge    not early -> presentOrValidate, else validate
     0x2fc308: (None, 0x1400004c),         # b 0x2fc438 (blr x8)
     0x2fc434: (0xf9408d08, 0x17ffffb0)}   # ldr x8, [x8, #0x118]  -> b 0x2fc2f4
for va, (old, new) in P.items():
    if old is not None:
        w = struct.unpack_from('<I', b, off(va))[0]
        assert w == old, 'unexpected code at %x: %08x' % (va, w)
    struct.pack_into('<I', b, off(va), new)
open(out, 'wb').write(b)
print('surfaceflinger: getDeviceCompositionChanges skips validate only when not early (9 words, 0x2fc2e8-0x2fc434)')
PY
cat "$R/surfaceflinger.d3" > "$SF"   # in place: owner, mode, SELinux label stay
rm -f "$R/surfaceflinger.d3"
[ "$(md5sum < "$SF" | cut -d' ' -f1)" = d6089f191c6c052b156e8ffd087deb5a ] || die "patched surfaceflinger md5 differs from the tested one"
set_layer "$STEP"
