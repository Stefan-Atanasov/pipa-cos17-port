# Findings for other Snapdragon 865/870 (sm8250, kona) ports

This page lists what we found while we made the ColorOS 17 port smooth and complete on the Xiaomi Pad 6 (pipa). Most
items apply to every kona device with a Xiaomi vendor (Pad 6, POCO F3 / Redmi K40 (alioth), Mi 10 / 11 series, Pad 5)
and to every OPLUS (ColorOS / OxygenOS / realme UI) port on such a vendor. Each item gives the symptom, the cause, the
fix and the port step that has it (`maintainer/port/steps/`). BUGS numbers point to `BUGS.md`.

Measure first. All smoothness items below came from Perfetto traces (FrameTimeline, `actual_frame_timeline_slice`)
and A/B runs, not from feel alone. `TESTING.md` has the methods.

## 1. Bluetooth calls (HFP client) have no sound (BUGS 285)

Symptom: the tablet shows a phone's call (O+ Connect with an iPhone, or any phone that uses the tablet as a hands-free
device), but after you answer there is no sound and no microphone. The audio HAL logs `start_hfp: cannot set hw params`,
or the HAL crashes.

Three separate faults, all in the Xiaomi vendor. LineageOS, crDroid and other pipa trees have the same config:

1. **`vendor/lib/libhfp.so` does not match the audio HAL.** Xiaomi's libhfp was built against an older
   `struct audio_device` (8 bytes shorter). From `adev->snd_card` (0x220 → 0x228) on, every field it reads is wrong,
   and `start_hfp` crashes or opens PCM devices on a garbage card number. Fix: 21 bytes of offsets (+8 for each field
   after the inserted member). Tool: `maintainer/hfpfix/patch_libhfp.py` (checks the stock md5 and disassembles each
   site before and after). Check your own pair of `audio.primary.*.so` and `libhfp.so` the same way: compare the
   offsets libhfp uses with the HAL's own code for the same fields.
2. **Wrong PCM ids in `audio_platform_info_intcodec.xml`.** libhfp opens four PCMs: the HFP usecase id as playback
   and capture, and `hfp_pcm_dev_id` both ways. Xiaomi sets the usecase "in" id 12 (the "out" id stays the default 5 =
   AFE proxy, playback only) and `hfp_pcm_dev_id` 39 (TX CDC DMA5, capture only). Both directions cannot open. Working
   ids on kona: usecase out **12** (MultiMedia10 playback, starts the speaker port), usecase in **36** (SLIMBUS_7
   hostless capture, starts the Bluetooth SCO receive port), `hfp_pcm_dev_id` **34** (MultiMedia6 = the only ASM
   loopback front end).
3. **Empty mixer paths and a missing kernel route.** `hfp-sco` is empty in Xiaomi's and in Qualcomm's kona
   `mixer_paths.xml`; the HAL looks for `hfp-sco speaker` / `hfp-sco-wb speaker`. Qualcomm's kona design sends the
   phone's audio to the speaker with an AFE port loopback (`WSA_CDC_DMA_RX_0 Port Mixer SLIM_7_TX`). Pipa's speakers are
   on TDM (`TERT_TDM_RX_0`, Awinic amplifiers), and `TERT_TDM_RX_0 Port Mixer` has no `SLIM_7_TX` input. Kernel fix: one
   `SOC_DOUBLE_EXT("SLIM_7_TX", …, MSM_BACKEND_DAI_TERT_TDM_RX_0, MSM_BACKEND_DAI_SLIMBUS_7_TX, …)` entry and one route
   in `techpack/audio/asoc/msm-pcm-routing-v2.c` (kernel walt-hi19w). The microphone goes to the phone through the
   MultiMedia6 loopback (`MultiMedia6 Mixer TX_CDC_DMA_TX_3` + `SLIMBUS_7_RX Audio Mixer MultiMedia6`). Paths:
   `maintainer/hfpfix/patch_hfp_config.py`, step d8.

Test notes: without a real call the Bluetooth chip's SLIMbus interface is not up (`btfm_slim_hw_init: failed to get
slimbus btfmslim_slave logical address: -6`), so only a real call proves the route. OPPO phones prefer the O+ Connect
Wi-Fi relay and do not open HFP to an "OPPO pad"; to test with one, connect the HFP client role from the tablet
(`IBluetoothHeadsetClient.setConnectionPolicy` + `connect` as root). Open items: libhfp's volume control writes
`Internal HFP RX Volume` (the internal BT SCO port), not `SLIMBUS_7 LOOPBACK Volume`; the loopback has no echo
canceller.

## 2. SurfaceFlinger timing on an OPLUS system (BUGS 258, 275)

- Give SurfaceFlinger the stock OPPO budget at 120/144 Hz: one SF phase offset of **-5 ms** for late, early and
  earlyGl, app offsets +1 ms (stock ColorOS 17 phones run SF phase about -4.8 ms). Different late/early offsets made
  each late↔early switch cost a frame. Steps c2, d1.
- **OPLUS SF latches unsignaled buffers** with its own switch `oplus.debug.sf.latch_unsignaled`; the AOSP props
  (`debug.sf.latch_unsignaled`, `debug.sf.auto_latch_unsignaled`) do not stop it. SF's GPU composition then waits on the
  app's fence (kgsl sync wait) and misses the refresh. Turn the OPLUS switch off. Step c6.
- **Composer without ExpectedPresentTime:** the Xiaomi display composer does not support it, so SF presented
  device-composited frames one refresh early after idle. Hold them to their earliest present time, as AOSP does for
  such a composer. Step d3.

## 3. CPU placement (BUGS 271, 273, 276)

- The Xiaomi `post_boot` parks the prime core (cpu7) with core_ctl `min_cpus 0`; the OPLUS hints never raise it. Keep
  cpu7 available while the screen is on (event-driven: screen on/off). Step c8.
- Put the display composer HAL threads on CPUs 4-6 at each service start: its validate on the A55 cores took up to
  3.5 ms and started most late-frame runs. Step c7.
- Put the SurfaceFlinger main thread and RenderEngine on the big cores (4-7): a commit on a little core took 5-7 ms
  instead of 1.1-1.3 ms. Step d2.

## 4. QTI perf HAL on a ported system (BUGS 262, 263, 282)

- The port vendor's `init.qcom.rc` lost the stock QTI lines: `/data/vendor/perfd` was never created, and the HAL ran
  without its state files. Restore the stock setup (create the folder, delete `default_values` at each boot). Step c4.
- `libdolphin` (QTI SurfaceFlinger extension) logs "perf-hal not ready (rc=-1), retry in 1s" forever when the HAL has
  no config for probe hint 0x109E. It uses the HIDL perf@2.2 client from `ro.vendor.extension_library`, not AIDL perf2.
  An inert 0x109E entry makes it ready. Step c5.
- The perf HAL sends launch/scroll boosts to Xiaomi's `mi_thermald` through `/sys/class/thermal/thermal_message/boost`.
  On a ported system this write is denied (~1200 denials per session): allow `vendor_hal_perf_default` to write
  `sysfs_thermal`. Step d6.

## 5. Refresh rate (BUGS 251, 259, 266)

- OPPO touch idle (OTI) lowers the panel to 60 Hz about 2.5 s after the last touch when the content runs below 45 fps
  (a playing video). With `"ignore_emitevent": true` SF did not tell the apps, so video in Opera/Chrome stuttered.
  Step c1.
- OTI also lowers the rate early when the content is idle (`content_gap_ms`), so the first frames of the next gesture
  skipped a refresh. Step c3.
- Kernel (sde_encoder, walt-hi19t/u): the VRR switch waits for a point inside the current frame, measured on the
  current (old) frame length, and accepts the front porch. Before, a switch from 60 Hz often waited one more frame.

## 6. Apps, defaults and other items

- Set `ro.hwui.use_vulkan=true` as stock OPPO does (BUGS 274). Without it only libhwui's built-in list (launcher,
  SystemUI, camera, wallpapers) uses Vulkan. Step c9.
- OPLUS charger service: `OplusBatteryService.getDataFromHalByUpdate` calls `ICharger.getChgConfig(<type>, "Update")`
  about once a second and parses the answer as `{"Update":{…}}`. A charger HAL shim that answers "0" makes
  system_server throw every second. Answer `{"Update":{}}`. Step d7 (BUGS 283).
- Unlock stutter with the big clock (BUGS 286): OPPO's "OneShot" unlock moves the lock-screen clock into the
  home-screen clock widget. The kona GPU (Adreno 650) is fully busy for ~0.6 s during this animation; unlocks without it
  run at 120 fps. There is no look-preserving fix in the ROM; without the big clock widget, unlock is smooth.
- To A/B test a patched SystemUI (or another priv-app on a read-only partition) without a reflash: put the APK on a
  tmpfs, remount that tmpfs read-only, and bind it over the original. On a writable file system ART tries to make an
  `oat/` folder next to the APK and fails; on a read-only one it compiles to dalvik-cache. Back up the stock
  odex/vdex (filter `speed` for SystemUI) and restore them afterwards.

## 6a. App opens freeze behind memory reclaim (kernel hi20a, BUGS 295)

- Symptom: an app open sometimes takes up to 1 s; the trace shows `startActivity` in D state on the mm lock while
  the window manager lock is held (all touches wait).
- Cause: OPPO Osense idle compression (`compactProcessProcfs`) writes `/proc/<pid>/reclaim`. The QCOM 4.19
  `fs/proc/task_mmu.c` reclaim walk holds `mmap_read_lock` over the whole address space (962 ms measured).
- Fix (any SM8250 4.19 kernel with QCOM per-process reclaim, alioth too): in the pte walk callback return `-EAGAIN`
  when `mmap_lock_is_contended(walk->mm)`, and `break` out of the vma loops when `walk_page_range` returns non-zero.
  Result: compression stops after 32-212 ms, app opens 99-214 ms.

## 6b. Touch firmware (Xiaomi Pad 6 / pipa, BUGS 287)

Full research with addresses, file format, experiments and open ideas: [TOUCH-RESEARCH.md](TOUCH-RESEARCH.md).

Xiaomi's published pipa kernel source has the Novatek NT36532 touch firmware **v18**
(`firmware/novatek_nt36532_m82_fw_csot.bin.ihex` and `_tm`). The stock HyperOS kernels (OS1.0.15 global, Dec 2024, and
OS2.0.20 CN, Apr 2026; identical in both) have **v25**. Every custom pipa kernel we checked (PixelOS, iqraOS, older
ports) still has v18. Measured with `getevent` on the touch device (finger swipes, 10 s):

| Screen | v18 | v25 |
|---|---|---|
| 60 Hz | 120 reports/s | 120 |
| 90 Hz | 90 | **180** |
| 120 Hz | 120 | 120 |

The game-mode command (0x7A) does not change the rate on either version; the "180" shown by Game Space / Game Turbo at
90 Hz is the requested value. The chip has no flash: the driver writes the firmware into the chip's RAM at every boot
and resume, so swapping it is safe and an older kernel brings v18 back. How to get v25: unpack the stock `boot.img`,
find the two 245760-byte blobs in the kernel Image (start `00 02 00 00 00 00 00 00`, end `NVT`, version byte at
size - 4096 with its inverse after it; tell CSOT and Tianma apart by byte similarity to the v18 files), write them as
ihex in the same layout (16-byte records, type 02 segment records every 64 KiB). The panel type comes from the lockdown
info (0x42 = CSOT, 0x36 = Tianma). `dmesg | grep nvt_get_fw_info` shows `fw_ver=0x19` with v25.

**Why 180 at 90 Hz and not more at 120 or 144 (firmware analysis, BUGS 287).** The touch MCU is an Andes NDS32
(AndeStar V3). binutils leaves about 2300 of its 16-bit EX9/IFC instructions undecoded, so we wrote our own decoder
(100 % coverage) and matched 818 of 819 functions between v18 and v25. Tools: `maintainer/touchfw/`.

- The kernel tells the firmware the refresh rate with a code (`dsi_panel_match_fps_pen_setting`, DCS page 0x10):
  60 and 120 Hz = code 0 ("pen family"), 144 Hz = code 1, 90 Hz family = code 2.
- **The whole 90 Hz difference is one word.** For code 2 the firmware writes a sub-frame skip mask: v18 `0xfffffaaa`
  (drops every second touch sub-frame: 90/s), v25 `0xffffffc0` (keeps them: 180/s). v25.bin 0x151ec, v18.bin 0x14e48.
- At 60/120/144 the mask is off and the display timing gives one touch frame per 120/144 Hz frame. A 120 Hz frame
  has 5 scan slots: the finger frame needs 3, the pen beacon about 2. Two finger frames would need 6, so
  **240 touch reports per second at 120 Hz is not possible in the firmware**, and 144 Hz gives 144/s.
- Tried and failed (test kernels, RAM boot only): sending the 90 Hz code at 120 Hz (`tp_code_120=90`) tears the
  picture on touch and touch stays 120/s; an added 100 Hz mode with the 90 Hz code makes the panel ESD check fire
  (screen off/on loop). Not tried: finger-only scan records at 60/120 Hz (`maintainer/touchfw/patch_E1_nopen_cfg.txt`):
  the pen would stop working there and the gain would be an uneven ~200/s at most.

Result: 180 reports/s at 90 Hz is the maximum of this panel; at 120 and 144 Hz touch runs at the refresh rate.

## 6c. Touch IC reset on 60 -> 144 Hz switches (Pad 6, BUGS 299)

Symptom: in apps that run at 144 Hz (OPPO's rule for Chrome and Google, also in Auto and the 120 mode), the first
touch after a short idle acts like a tap and a scroll does not start. `dmesg` shows `Recover for fw reset, FD` from
the NT36532 driver: the touch firmware watchdog released all fingers and loaded the firmware again (~230 ms).

Cause: on a switch from 60 Hz to anything other than 120, Xiaomi's display driver sends `DSI_CMD_SET_DISP_PEN_CLEAR`
(DCS `B2 80`) in `sde_encoder_kickoff`, after waiting for a "safe" scan line (`sde_encoder_vid_wait_for_active`).
Xiaomi's window ends at 3/4 of the visible lines. Our kernel hi19t/hi19u widened it to the front porch (up to 1/32
frame before vsync) to make 60 -> 120 switches one frame faster (BUGS 266). On the PEN_CLEAR path that let the command
land right before vsync, and the touch IC reset every time (6 of 6 in a test; firmware v18 the same, so not v25).

Fix (`walt-hi20b`): the PEN_CLEAR path (60 -> non-120, both waits) uses Xiaomi's stock window again; 60 -> 120 has no
PEN_CLEAR and keeps the fast window. Test, 144 Hz mode, scroll start after 4 s idle: hi20a 6/6 resets, hi18 0/7,
hi20b 0/7. Lesson for SM8250 ports with a Xiaomi panel driver: do not change the wait window on paths that send
panel commands the touch IC listens to.

## 7. What did not help (so you do not repeat it)

- SkiaGL for the launcher, RenderEngine `skiavkthreaded` vs `skiaglthreaded`, Pixel-style ADPF config, core_ctl "all
  cores online", 4 SF buffers with GL back pressure off: no gain or worse in A/B runs (BUGS 277, `BUGS.md` m35-m46).
- The live blur and SystemUI's unlock blur are not the cause of unlock stutter (A/B tested).
