# Touch research: Xiaomi Pad 6 (pipa), Novatek NT36532

Everything we know about the Pad 6 touch controller, its firmware and how the kernel and the panel talk to it: file
formats, addresses, measurements, what we tried and what is still open. Written so that someone else can continue
from here. Updated 2026-12-10. Tools: [`maintainer/touchfw/`](maintainer/touchfw/README.md). Short version for
other SM8250 ports: [SM8250-FINDINGS.md](SM8250-FINDINGS.md) sections 6b and 6c. Bug numbers refer to
[BUGS.md](BUGS.md).

Results in one line each:

- Firmware **v25** (stock HyperOS) gives **180 touch reports/s at 90 Hz**; v18 (Xiaomi's kernel source, every custom
  ROM we checked) gives 90. The whole difference is one 32-bit constant.
- At 60/120 Hz touch reports at 120/s, at 144 Hz at 144/s. **240/s at 120 Hz does not fit** in the firmware's scan
  schedule (pen scans share the frame). Two kernel-side tricks were tested and failed.
- A panel command sent at the wrong moment of the frame (PEN_CLEAR) **resets the touch IC**: the scroll you started
  turns into a tap. Fixed in kernel `walt-hi20b` (BUGS 299).

**Research package** (firmware files, analysis outputs, tools): [touchfw-re-20261210.7z](https://drive.usercontent.google.com/download?id=1QGEcwJzNBZ5XCldzyO9veTDEIyPTdphf&export=download&confirm=t) (1.2 MB, md5 `8f54f9ee1d97b202a07ac7b887315081`): v18 and v25 firmware for both panels (bin and the driver's ihex), the code/data parts, the full disassembly, function match, diffs, MMIO and scan-config dumps, and the untested E1 firmware. Unpack it and run the tools inside it.

Statements marked *(guess)* are our reading of the code, not confirmed by a test.

## 1. Hardware and software stack

| Part | What it is |
|---|---|
| Panel | `m82` 2880x1800 video-mode LCD with VRR (60/90/120/144 Hz modes), two vendors: CSOT (`dsi-panel-m82-42-02-0b-video.dtsi`, panel id `0x4D38324100420200`) and Tianma (`m82-36-02-0a`, `0x4D38324100360200`) |
| Touch IC | Novatek **NT36532**, two chips in cascade (master + slave), SPI. Finger device `NVTCapacitiveTouchScreen`, pen device `NVTCapacitivePen` (Xiaomi Smart Pen 2) |
| Touch MCU | Andes **NDS32** (AndeStar V3, N1H class), code big-endian. **No flash**: the firmware lives in RAM |
| Kernel driver | `drivers/input/touchscreen/nt36532/` (`nt36xxx.c`, `nt36xxx_fw_update.c`, `nt36xxx_mem_map.h`) |
| Firmware files | `firmware/novatek_nt36532_m82_fw_csot.bin.ihex` and `_fw_tm.bin.ihex` (ihex built into the kernel) |
| Panel side | Xiaomi display code in `techpack/display/msm/dsi/dsi_panel_mi.c` and `sde/sde_encoder.c` |
| Android side | Our touch shim (`maintainer/touchshim/`): maps ColorOS Game Assistant touch settings (IOplusTouch nodes) to Xiaomi's touch feature commands |

The driver downloads the firmware into the chip at **every boot and every resume** (screen on). A test firmware
therefore only lives as long as the kernel that carries it: `fastboot boot` a test kernel and nothing on the device
changes. This makes firmware experiments cheap and safe.

## 2. Firmware versions and where to get them

| Version | Where | `dmesg \| grep nvt_get_fw_info` |
|---|---|---|
| v18 | Xiaomi's published pipa kernel source; PixelOS (2026-08), iqraOS 1.0/3.1, our kernels before `walt-hi19x` | `fw_ver=0x12` |
| v25 | Stock HyperOS kernels: OS1.0.15 global (Dec 2024) and OS2.0.20 CN (Apr 2026), identical; our kernels since `walt-hi19x` | `fw_ver=0x19` |

Getting v25 out of a stock `boot.img`: unpack it, search the kernel `Image` for 245760-byte blobs that start with
`00 02 00 00 00 00 00 00` and end with `NVT`. The version byte is at `size - 4096` and the next byte is its inverse
(sum 0xFF). Tell CSOT and Tianma apart by byte similarity to the v18 files. `mkihex.py` writes the ihex in the driver's
layout (16-byte records, type 02 segment records every 64 KiB); `mkihex.py check` proves the generator reproduces
Xiaomi's v18 ihex byte for byte. The panel vendor at runtime comes from the lockdown info (0x42 = CSOT, 0x36 = Tianma).

## 3. Firmware file format (245760 bytes)

From `nt36xxx_fw_update.c` and verified on v18 and v25 (`fwpatch.py verify` recomputes every CRC and matches):

| Offset | Content |
|---|---|
| 0x000 | Header, master: ILM {bin offset, SRAM address, size} (3 x u32 LE), at 0x0c DLM {bin, SRAM, size}, CRC ILM at 0x18, CRC DLM at 0x1c, flags at 0x20 (bit 1 = cascade), info sections from 0x30 (16 bytes each: SRAM, size, bin, CRC) |
| 0x100 | Header, cascade slave (v25 has both; both carry the ILM/DLM CRCs) |
| 0x200 | **ILM** = code, loaded to SRAM 0 (v18 0x1cddf bytes, v25 0x1d1bb) |
| 0x22000 | **DLM** = data, loaded to SRAM 0x100000 |
| size - 4096 | Version byte, then its inverse |
| end of a 4 KiB sector | `NVT` end flag: the driver writes up to here |

CRC: **CRC-32/MPEG-2** (poly 0x04C11DB7, init 0xFFFFFFFF, no reflection, no xorout) over size+1 bytes, each
little-endian 32-bit word fed MSB first. For the 256-byte header blocks the CRC is the last word and covers the first
0xfc bytes. With `hw_crc` the driver does not compute CRCs itself: it hands the stored values to the chip, whose CRC
engine checks the loaded SRAM. A patched bin with wrong CRCs fails the download ("Download Firmware failed"), so always
patch with `fwpatch.py` (it fixes all CRCs).

## 4. MCU, instruction set and disassembly

- NDS32 / AndeStar V3, big-endian code. `$gp` = 0x115ac8 (v18) / 0x115ad0 (v25). Functions return with `ret5 $lp`.
- binutils (`nds32le-elf-objdump -b binary -m n1h_v3 -EB`, Arch package `nds32le-elf-binutils`) decodes the base
  ISA but not about **2300 compressed 16-bit instructions**:
  - `ex9.it` (imm5 `0xdd40|i`, imm9 `0xea00|i` for i >= 32): executes entry i of the **ITB table** (v25 at 0x1c100).
    `j`/`jal` inside the table are absolute (`{PC[31:25], imm24, 0}`).
  - `ifcall9` (`0xf800|imm9`, target = pc + imm9*2), `ifcall` (`0x4e00xxxx`, target = pc + sext16*2), `ifret16`
    (`0x83ff`): inline-function calls without touching `$lp`.
- `nds32dis.py` uses objdump as an oracle for the base ISA and adds EX9/IFC, recursive descent from reset/vectors/ITB,
  and switch tables: **100 % coverage**. `funcs.py` matched **818 of 819 functions** between v18 and v25;
  `semdiff.py` shows 57 functions with real differences (most are only shifted addresses).
- MMIO lives at 0x1f0000-0x1fffff (`mmiodiff.py` lists the accesses per function).

## 5. How the kernel and the panel talk to the touch IC

### 5.1 Refresh rate code (panel DCS, page 0x10)

On every refresh switch Xiaomi's display code calls `dsi_panel_match_fps_pen_setting()` (`dsi_panel_mi.c`), which
sends a per-rate command set from the panel dtsi (`qcom,mdss-dsi-dispparam-pen-<rate>-command`). CSOT panel:

| Rate | Commands (after `FF 10`, `FB 01`) | Firmware code at MMIO 0x1fb221[1:0] |
|---|---|---|
| 60 Hz | `B3 40`, `B2 91` | 0 ("pen family") |
| 120 Hz | `B3 40`, `B2 91` | 0 |
| 90 Hz | `B3 80`, `B2 00` | 2 |
| 144 Hz | `B3 00`, `B2 00` | 1 |
| PEN_CLEAR (60 -> non-120 only) | `B2 80` | |

*(guess)* `B3` is the touch-rate code that reaches the firmware; `B2` switches the pen sync/beacon timing (on at 60 and
120, the rates the pen scans at). `sde_encoder_kickoff` sends PEN_CLEAR only when switching from 60 Hz to a rate other
than 120 (see section 7).

### 5.2 Touch feature commands (driver -> firmware)

`nt36xxx.c` writes Xiaomi touch features with commands 0x70-0x7A (`touchfeature_addr = {0x7A, 0x71, 0x78, 0x70, 0x79,
0x72}`): game mode (0x7A), UP threshold, tolerance, aim sensitivity, edge filter, orientation. In the firmware a level
handler at 0x4bc8 (v25) takes them. v25 adds one touch-level parameter at DLM 0x113d62 (levels 0-4 = 15/12/9/6/3).
**Game mode (0x7A) does not change the report rate** on either version. The "180 Hz" Game Assistant shows is only the
requested value (COSA writes IOplusTouch node 26: `78` = standard, `f0` = ultra, `b4` = 180).

Because the IC loses its state at every resume, the driver must send the features again after each firmware download.
Kernel `walt-hi5` added `nvt_touchmode_after_download()` (game mode, UP threshold, tolerance, tap, aim, edge,
orientation restored after resume, retry and watchdog; BUGS 128).

## 6. Report rate: what the firmware does (BUGS 287)

### 6.1 Measured (getevent, finger swipes, 10 s)

| Screen | v18 | v25 |
|---|---|---|
| 60 Hz | 120/s | 120/s |
| 90 Hz | 90/s | **180/s** (2 reports per frame, 4.8-6.3 ms apart) |
| 120 Hz | 120/s | 120/s (8.34 ms) |
| 144 Hz | 144/s | 144/s |

How to measure: `getevent -lt /dev/input/eventN` on `NVTCapacitiveTouchScreen` (root), swipe for 10 s, count
`SYN_REPORT` lines per second and look at the gaps. Touch sample-rate apps show the same numbers.

### 6.2 The 90 Hz difference: one word

The rate code is read from MMIO 0x1fb221[1:0]. For code 2 (90 Hz family) the function at 0x14fb2 (v25; 0x14c0e in
v18) writes a **sub-frame skip mask** to MMIO 0x1fc330:

| | Mask | Effect | Location |
|---|---|---|---|
| v18 | `0xfffffaaa` | drops every second touch sub-frame: 90/s | bin 0x14e48 `44 1f fa aa` (`movi`) |
| v25 | `0xffffffc0` | keeps them: 180/s | bin 0x151ec `44 1f ff c0` |

For codes 0 and 1 masking is off. The only other v18 -> v25 data changes: DLM 0x11371e `30 -> 50` (meaning unknown)
and the new touch-level parameter (5.2). No other frame-rate constants changed.

### 6.3 Scan schedule: why 240 at 120 Hz does not fit

The firmware picks one of **21 scan-config records** (0xa4 bytes each) per mode from an index table in the DLM:
bank A at 0x100040 (used when DLM 0x114a8f == 1) or bank B at 0x109440. `scancfg.py` dumps them. Each record lists
scan **units** (per unit: type / class / two timing fields, *(guess)* for the field names) and a mask of the units that
belong to the finger frame.

| Records | Units | Used for *(guess from the code paths)* |
|---|---|---|
| e0-e8 (bank A), e9-e16 (bank B) | 8-12, with pen units (type 26-31, 36) | 60 / 120 Hz family: finger + pen beacon + pen data |
| e19, e20 "np" | 6 | finger only, no pen units: 90 / 144 Hz |
| e2, e17, e18 | 1-3 | special (idle / gesture) |

At 120 Hz one display frame has **5 scan slots**: the finger frame takes 3, the pen units (4) about 2. The firmware
sends one report per record cycle and the cycle is tied to the display frame. Two finger frames per 120 Hz frame
would need 6 slots. That is why 120 Hz gives 120/s, and only 90 Hz (11.1 ms frame, no pen units) has room for two
finger sub-frames. At 144 Hz the frame is 6.9 ms: one finger frame.

## 7. Touch IC reset on 60 -> 144 switches (BUGS 299)

- Symptom: in apps that run at 144 Hz (OPPO's rate rule gives Chrome and Google 144 in Auto and in the 120 mode), the
  first touch after a short idle acts like a tap. `dmesg`: `Recover for fw reset, FD` (`nt36xxx.c`): the firmware
  watchdog released all fingers and the driver downloaded the firmware again (~190 ms + 35 ms wait).
- Path: idle drops the panel to 60 Hz. The touch asks for 144. In `sde_encoder_kickoff` Xiaomi's code waits for a scan
  line inside a "safe" window (`sde_encoder_vid_wait_for_active`), sends PEN_CLEAR (`B2 80`), waits a vblank and the
  window again, then commits the new mode.
- Xiaomi's window: from vsync + back porch to 3/4 of the visible lines. Our `walt-hi19t/u` (BUGS 266, faster 60 -> 120
  switches) accepted lines up to 1/32 frame before the next vsync, i.e. the front porch. PEN_CLEAR then landed there
  and the IC reset **every time**.
- Bisect (144 Hz mode, scroll start after 4 s idle): `hi20a` 6/6 resets, `hi18` 0/7, `hi19w` with firmware v18 6/6
  (not the firmware), `hi20b` 0/7.
- Fix (`walt-hi20b`): the PEN_CLEAR path uses Xiaomi's window again; 60 -> 120 sends no PEN_CLEAR and keeps the fast
  window. *(guess)* PEN_CLEAR changes the pen/touch sync the IC listens to; arriving right before vsync, it breaks the
  scan in progress and the watchdog fires.

## 8. Other touch bugs fixed on the way

| BUGS | Problem | Cause and fix |
|---|---|---|
| 84 | Touch dead until screen off/on (also on HyperOS) | Resume skipped the SPI pinctrl/IRQ restore after double-tap was turned on with the screen off; also failed firmware downloads on resume. Fixed in `walt-r19`, retry in `r21`, PANEL_DEAD power cycle in `r22` |
| 128 | Game Assistant touch settings lost after screen off/on | IC state lost at every firmware download; `walt-hi5` restores all features after each download |
| - | Touch less exact while charging | The firmware needs the charger state (noise mode); `walt-r9` sends it |

## 9. Experiments

| Experiment | Result |
|---|---|
| Firmware v25 instead of v18 | **Works**: 180/s at 90 Hz. Shipped since v12 (`walt-hi19x`) |
| Game mode command 0x7A on/off | No rate change on either firmware |
| 90 Hz rate code at 120 Hz (test kernel `hi19x-tp`, `msm_drm.tp_code_120=90`, RAM boot) | **Failed**: picture tears/splits on touch, touch stays 120/s |
| Extra 100 Hz mode (VFP) with the 90 Hz code (`hi19x-tp100`) | **Failed**: panel ESD interrupt -> PANEL_DEAD -> screen off/on loop |
| PEN_CLEAR window (BUGS 299) | Stock window = no resets; front porch = reset every time |
| **E1** finger-only records at 60/120 Hz (`maintainer/touchfw/patch_E1_nopen_cfg.txt`, `out/v25_E1_test.bin`) | **Not done**: the pen would stop working at 60/120; gain only if the scan sequencer runs frames independently of vsync, then about 200/s, uneven; never 240 |

## 10. Open questions and ideas for whoever continues

1. **Does the scan sequencer free-run?** E1 answers it: boot a kernel with the E1 firmware (`fastboot boot` only),
   measure 120 Hz with getevent. If reports stay at 120/s, the schedule is locked to vsync and higher rates at 120 Hz
   are closed for good.
2. **Pen-aware switching:** use the finger-only records only while no pen is attached (the driver knows pen
   connect/disconnect). Only useful if (1) shows a gain.
3. **Meaning of DLM 0x11371e (30 -> 50 in v25)** and the record fields (type/class/timing). A side-by-side of the
   record use per rate code would confirm or correct the table in 6.3.
4. **Pen report rate:** not measured on v25 at each rate (`NVTCapacitivePen`, same getevent method).
5. **Latency rather than rate:** the time from touch to report (UP threshold, tolerance, the 0x70-0x7A levels) was not
   measured; a high-speed camera test against v18 would show whether v25 or the levels change it.
6. **Pad 5 (nabu, NT36523):** same vendor, same NDS32 family. The EX9/IFC decoder and the CRC tool should work there
   with new addresses.

Safety rules we kept: firmware tests only in a RAM-booted kernel (`fastboot boot`), never flashed; keep a known-good
boot image; a bad firmware shows as "Download Firmware failed" in dmesg and no touch, and a normal reboot brings the
installed kernel and its firmware back.
