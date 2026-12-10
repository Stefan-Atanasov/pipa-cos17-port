#!/usr/bin/env python3
"""BUGS 285 (2026-12-09): calls answered on the tablet (iPhone / Android phone over Bluetooth HFP, O+ Connect) are silent.

When Bluetooth starts the call audio (setParameters hfp_enable=true) the 32-bit audio HAL crashes: SIGSEGV in
platform_set_mic_mute(NULL) called from /vendor/lib/libhfp.so (start_hfp, inlined in hfp_set_parameters). libhfp.so
was built against a struct audio_device 8 bytes smaller than the one of the vendor's audio.primary.kona.so (the
newer audio_hw_device has two more function pointers), so every adev field it touches is read 8 bytes too low:
adev->platform comes out NULL. struct audio_usecase, struct stream_out (device_list +0xe0) and the hfp_init function
table (12 pointers, CAF order) are the same in both. This patch adds 8 to the 21 adev field offsets in libhfp.so:
  mixer 0xe4->0xec (4x), primary_output 0xf4->0xfc, usecase_list 0x108/0x10c->0x110/0x114 (3x), voice.mic_mute
  0x1bd->0x1c5, enable_hfp 0x1e7->0x1ef (3x), mic_muted 0x1e8->0x1f0, snd_card 0x220->0x228 (4x),
  platform 0x234->0x23c (2x), ext_hw_plugin 0x32c->0x334 (2x)
(HAL offsets from voice_start_usecase, voice_set_mic_mute, platform_set_mic_mute and the ext_hw_plugin call sites).
usage: patch_libhfp.py <stock libhfp.so (32-bit, md5 fe6350d5...)> <out>
"""
import hashlib, struct, subprocess, sys

STOCK_MD5 = "fe6350d55cdc7952a5719408a9a0e7fa"
# (vaddr, expected disassembly); the code segment is loaded at file offset vaddr - TEXT_DELTA
LDST = [  # Thumb-2 T3 load/store with imm12 in the second halfword
    (0x3ace, "ldr.w r0, [r8, #0xe4]"), (0x3d3e, "ldr.w r0, [r4, #0xe4]"), (0x3f0c, "ldr.w r0, [r5, #0xe4]"),
    (0x491c, "ldr.w r0, [r4, #0xe4]"), (0x4312, "ldr.w r2, [r11, #0xf4]"), (0x4352, "ldr.w r1, [r11, #0x10c]"),
    (0x4360, "str.w r9, [r11, #0x10c]"), (0x3b9c, "strb.w r4, [r8, #0x1bd]"), (0x4238, "ldrb.w r0, [r11, #0x1e7]"),
    (0x42f4, "strb.w r0, [r11, #0x1e7]"), (0x478e, "strb.w r6, [r4, #0x1e7]"), (0x452c, "ldrb.w r1, [r11, #0x1e8]"),
    (0x4438, "ldr.w r0, [r11, #0x220]"), (0x445a, "ldr.w r0, [r11, #0x220]"), (0x44ba, "ldr.w r0, [r11, #0x220]"),
    (0x44da, "ldr.w r0, [r11, #0x220]"), (0x42fe, "ldr.w r0, [r11, #0x234]"), (0x476c, "ldr.w r0, [r4, #0x234]"),
    (0x4386, "ldr.w r0, [r11, #0x32c]"), (0x46ee, "ldr.w r0, [r4, #0x32c]"),
]
ADD = (0x434e, "add.w r0, r11, #0x108")  # T3 modified immediate: 0x108 = ror(0x84, 31) -> 0x110 = ror(0x88, 31)

def dis(path, a, n=4):
    out = subprocess.run(["llvm-objdump", "-d", "--no-show-raw-insn", "--triple=thumbv7a",
                          f"--start-address={a:#x}", f"--stop-address={a + n:#x}", path],
                         capture_output=True, text=True, check=True).stdout
    for l in out.splitlines():
        if l.strip().startswith(f"{a:x}:"):
            return " ".join(l.split(":", 1)[1].split())
    raise SystemExit(f"no instruction at {a:#x}")

src, dst = sys.argv[1:3]
d = bytearray(open(src, "rb").read())
assert hashlib.md5(d).hexdigest() == STOCK_MD5, "libhfp.so is not the known stock file; re-check the offsets"
ph = subprocess.run(["llvm-readelf", "-l", src], capture_output=True, text=True, check=True).stdout
assert "LOAD           0x002a58 0x00003a58 0x00003a58 0x02798 0x02798 R E" in ph, "code segment moved"
TEXT_DELTA = 0x3a58 - 0x2a58
for a, want in LDST + [ADD]:
    assert dis(src, a) == want, f"{a:#x}: {dis(src, a)!r} != {want!r}"
for a, _ in LDST:
    o = a - TEXT_DELTA + 2
    hw2 = struct.unpack_from("<H", d, o)[0]
    struct.pack_into("<H", d, o, (hw2 & 0xF000) | ((hw2 & 0xFFF) + 8))
o = ADD[0] - TEXT_DELTA + 2
hw2 = struct.unpack_from("<H", d, o)[0]
assert hw2 == 0x7084, f"add.w encoding {hw2:#06x}"   # llvm-mc: #0x108 = 0b f5 84 70, #0x110 = 0b f5 88 70
struct.pack_into("<H", d, o, 0x7088)
open(dst, "wb").write(d)
for a, want in LDST + [ADD]:
    got = dis(dst, a)
    old = int(want.rsplit("#", 1)[1].rstrip("]"), 16)
    assert got == want.replace(f"#{old:#x}", f"#{old + 8:#x}"), f"{a:#x}: patched to {got!r}"
changed = sum(1 for x, y in zip(open(src, "rb").read(), d) if x != y)
print(f"patched {dst}: 21 adev offsets +8 ({changed} bytes changed), md5 {hashlib.md5(d).hexdigest()}")
