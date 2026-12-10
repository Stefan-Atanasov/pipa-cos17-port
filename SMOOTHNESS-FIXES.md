# UI smoothness fixes of the ColorOS 17 port (Xiaomi Pad 6 "pipa")

For a developer who ports ColorOS 17 (OPPO OPD2515 donor) to another SM8250 device, for example the Poco F3 (alioth).
This page collects every smoothness, jank and frame-drop fix of the pipa port. Step names (`99-d1-...`) are in
`maintainer/port/steps/`, BUGS numbers are rows in `BUGS-TODO.md`, kernel notes are in `docs/KERNEL.md` and
`docs/SM8250-FINDINGS.md`. Test scripts are in `maintainer/perfetto/`.

Pipa facts you need for the numbers: Snapdragon 870 (kona, Adreno 650), 11 inch LCD 1800x2880, 60/90/120/144 Hz, DSI video
mode, Xiaomi 4.19 kernel (we use Lineage sm8250 4.19 + OPPO UI First code + E404 display code, "walt-hi20a"), donor
ColorOS 17 runs on a Xiaomi vendor.

## 1. What "smooth" means here

- Target: 0 dropped SurfaceFlinger (SF) frames. Only the GPU may be the limit, never CPU placement, timing offsets or
  missing HALs. Stock ColorOS behaviour is the rule: no poll loops, event-driven fixes, nothing that stock OPPO does not do.
- Result today (pipa, ColorOS 17, default look = Rich animations + live blur): 0.5 % janky SF frames in a heavy UI
  run (measured 2026-12-10 on v12, 90 Hz, `traced_heavy.sh`: 17 of 3482 SF frames, 15 "Dropped Frame" + 2 "SurfaceFlinger
  GPU Deadline Missed"). At the start of the work (2026-11-25, BUGS 195) the same run dropped 2.4-3.1 % with Rich effects
  (Smooth tier: 0.3 %). With so few GPU misses, a lower render resolution (80 %) no longer helps the UI (same run at
  1440x2304: 1.2 %, within noise); it only lowers the load of heavy 3D games.
- The counters can lie. A fix that looks bad in one counter may be good in another (see "Measuring"). The user's own feel
  test decided several cases, for example SF +1 ms looked better in numbers and was "laggy" in use (BUGS 272).

## 2. How to measure

Everything is measured with Perfetto FrameTimeline. Do not trust the eye or `dumpsys gfxinfo` alone.

| Tool | What it does |
|---|---|
| `maintainer/perfetto/jank.cfg` | Perfetto config: sched, cpu freq, gpu freq, FrameTimeline, SF/HWC atrace, 110 s ring buffer |
| `maintainer/perfetto/traced_heavy.sh <label>` | One heavy UI run (`maintainer/heavy_mix.sh`: 10 cycles of app open, fling, close) under a trace, then the summary |
| `maintainer/perfetto/frame_summary.py <trace>` | SF frames by jank type, launcher janky / Buffer Stuffing / App Deadline, DRM commits > 4 ms |
| `maintainer/perfetto/open_close_run.sh` + `open_close_gaps.py` | 20 real icon taps and home gestures, counts hitches per open and per close |
| `maintainer/perfetto/rapid_run.sh` + `open_close_ana.py` | "Rapid" test: 6 apps opened and closed back to back with overlapping animations |
| `maintainer/perfetto/switch_run.sh` + `switch_ana.py` | Refresh-rate switch after idle (8x 3 s idle + swipe) |
| `maintainer/perfetto/kgsl_fence.sh/.py`, `oc_kdisp.cfg` | Kernel display and GPU fence tracing (sde/drm commit waits, kgsl queue) |
| `maintainer/perfetto/ui_run.sh` | Scroll and shade tests |

Recipe, short version:

```
# tablet unlocked, screen on, landscape, hands off
adb push maintainer/perfetto/jank.cfg /data/local/tmp/jank.cfg
setprop persist.traced.enable 1        # as root; the donor's traced.relay_producer_port=vsock line must be removed
cat /data/local/tmp/jank.cfg | perfetto --txt -c - -o /data/misc/perfetto-traces/ab.pftrace --background
# ... run the UI load ...
kill -TERM $(pidof perfetto)           # then pull the trace; set persist.traced.enable back to 0
python3 maintainer/perfetto/frame_summary.py ab.pftrace
```

Tracing needs `traced` to start: the donor ships `traced.relay_producer_port=vsock://-1:2010`; the pipa kernel has no vsock,
so traced died. We removed that line (step `12-2j-keyboard-guard-sf-props.sh`). On alioth check the same.

What to look at:

- SF frames by jank type (`actual_frame_timeline_slice` of the surfaceflinger process): "SurfaceFlinger GPU Deadline
  Missed", "Buffer Stuffing", "SurfaceFlinger CPU Deadline Missed", "Display HAL", "Prediction Error".
- Launcher frames: janky share, Buffer Stuffing, "App Deadline Missed".
- Long `DRMAtomicReq::Commit` slices (> 4 ms): slow kernel display commits.
- For open/close tests count what the eye sees: a gap between two presents longer than 1.5 refresh periods inside the
  animation ("hitch"). Since BUGS 280 `open_close_gaps.py` also has a REAL line from the display present fences (OPLUS SF
  logs them as `VsyncPredictionError actualNs`). FrameTimeline sometimes misses a frame and logs early frames at their
  early time, so trust REAL over the FrameTimeline lines.
- Rules that saved time: (1) repeat each A/B 4-5 times, interleaved, on a warm system, with a framework restart and a
  warm-up run per config (late frames come in bursty chains: one run proves nothing, BUGS 273). (2) Pipeline caches are
  cold after a flash: ignore the first run. (3) Check battery > 30 % and temperature before long benchmarks.
  (4) Layer tracing (MODE_ACTIVE) slows SF itself: do not compare hitch counts from such runs.

## 3. SurfaceFlinger

### 3.1 One SF phase offset, stock OPPO budget (steps `99-c2-sf-offsets-cpuctl.sh`, `99-d1-sf-offsets-stock.sh`; BUGS 258, 275)

- Symptom: hitches inside open/close animations, even with a free GPU.
- Root cause: the first port tuning (step `14-2l-sf-big-cores.sh`) used different offsets for late (-4 ms, vendor), early and
  earlyGl (-6.5 ms) and early app (-1.5 ms). Every switch between late and early path, and every "early present" (HW frame
  done before the previous vsync), cost one refresh. Later: with only -2.5 ms SF had 10.8 ms at 120 Hz, which is not
  enough when nearly every frame in open/close is GPU-composed (blur, rounded windows).
- Stock reference: the user's ColorOS 17 phone (PMX110) runs SF phase -4.77 ms = SF duration 13.1 ms at 120 Hz in all
  three modes.
- Fix, product `build.prop`:

```
debug.sf.high_fps_late_sf_phase_offset_ns=-5000000
debug.sf.high_fps_early_phase_offset_ns=-5000000
debug.sf.high_fps_early_gl_phase_offset_ns=-5000000
debug.sf.high_fps_late_app_phase_offset_ns=1000000
debug.sf.high_fps_early_app_phase_offset_ns=1000000
debug.sf.high_fps_early_gl_app_phase_offset_ns=1000000
debug.sf.predict_hwc_composition_strategy=1
```

  The product build.prop must carry them: the vendor build.prop sets Xiaomi values and loses against product only if you
  write them there (2l found that the system_ext value never applied).
- Measured (rapid open/close, Rich + live blur, visible hitches per open/close): -2.5 ms 0.49/0.82 -> -5 ms 0.29/0.20.
  Open/close with Smooth, 20 taps: 2l offsets 1.05/0.30 -> -2.5 ms 0.10-0.20/0.15-0.20.
- Cost: slow single opens went from 0.20 to about 0.5 hitches per open (first animation frame, see 3.3).
- Alioth notes: use the same idea, not the same number. Read the stock phone: `dumpsys SurfaceFlinger` (or the
  `debug.sf.*.sf.duration` values) on a real OPPO device of the same refresh mode. A 120 Hz phone has an 8.33 ms period;
  the pipa 120 Hz mode is the same, so -5 ms is a fair start. Test -4, -5, -6.5 in your own rapid test.

### 3.2 No unsignaled latch (step `99-c6-oplus-no-unsignaled-latch.sh`; BUGS 265)

- Symptom: after some time open/close got much worse (8-14 open hitches and 9-16 close hitches per 20 taps), same build.
- Root cause (kgsl fence trace): OPLUS SF latches app buffers whose GPU work is not finished. Its own switch is
  `oplus.debug.sf.latch_unsignaled`; the AOSP props `debug.sf.latch_unsignaled` and `auto_latch_unsignaled` do not stop
  it. SF's GPU composition then carried a kgsl sync wait on the app's fence (low priority RenderThread), sat 4.5-10 ms in
  the kgsl queue, and the DRM commit waited for it.
- Fix, product `build.prop`: `oplus.debug.sf.latch_unsignaled=0`.
- Measured: SF app-fence syncs 42 -> 0, commit waits > 4 ms 19 -> 0, open 8-14 -> 5, close 9-16 -> 1 per 20. No visible cost
  (SF shows the previous finished frame).
- Alioth notes: same OPLUS SF binary, so the same switch exists. Check the donor `surfaceflinger` for the string.

### 3.3 Hold early device-composited frames (step `99-d3-sf-validate-pace.sh`; BUGS 280)

- Symptom: after idle, nearly every slow single app open repeated one refresh at the first animation frame.
- Root cause (disassembly of the OPLUS `surfaceflinger`, C.09, md5 29b9536c): `HWComposer::getDeviceCompositionChanges`
  throws away `earliestPresentTime` and always calls `presentOrValidate`. AOSP validates and waits when
  now < earliest present time. The Xiaomi composer is HIDL 2.4 with no ExpectedPresentTime, so frames went out at once,
  one refresh early; the next (GPU) frame landed on time = a 2-refresh gap.
- Fix: binary patch of 9 words in `/system/bin/surfaceflinger` (AOSP condition: if now >= expected - frame period ->
  `presentOrValidate` as before, else `validate` and wait for the earliest present time). Details and offsets in the step
  header. The step checks the md5 and stops on another binary: you must find the call again.
- Measured (present fences): slow opens 0.95/0.95 -> 0.20/0.15 repeats per open; early idle frames 980/839 -> 22-30.
  A variant "always validate" was worse (+0.55 ms on every frame).
- Note: the first verdict "no gain" was wrong, because the FrameTimeline counter hides the problem. Use present fences.
- Alioth notes: this bug exists on any SM8250 vendor whose composer is HIDL 2.4 without ExpectedPresentTime. If your
  composer has it (check the HWC for `setExpectedPresentTime` or AIDL composer3), you do not need this patch. Guess:
  an AMOLED command-mode panel presents on TE and may show a different early-present pattern.

### 3.4 Back pressure (step `99-c7-composer-big-backpressure.sh`; BUGS 273)

- Symptom: once one frame slipped, SF stayed one refresh late for the rest of the animation ("late chains", about 460
  late frames per 20 open/close).
- Root cause: OPLUS SF reads `debug.sf.disable_backpressure` with default "1" (AOSP default "0"), logs "Disabling
  backpressure propagation" and never skips a commit to catch up.
- Fix, product `build.prop`: `debug.sf.disable_backpressure=0`. Needs the composer pin from 4.2 to be clean.
- Measured: late frames about 460 -> 9-24 per 20 open/close. The user feel test was fine.
- Without the composer pin one close animation showed a one-frame flash of the old window. OPPO set the default to "1" on
  purpose, so test closes with screen recordings.

### 3.5 Layer caching, vendor waits, other SF props

- `debug.sf.enable_layer_caching`: tried on in `12-2j`, turned off again in `15-2m-layer-caching-off.sh` (screen glitch in
  Settings search). Keep AOSP default (off).
- `26-2x-sf-no-hal-waits.sh`: SF blocked forever in `waitForService` for OPPO display HALs that do not exist (MixLut3D,
  IDisplayColorFeature, pixelworks IIris) and the tablet froze. `module/tools/patch_sf_waits.py` changes the four calls to
  `checkService`. Alioth will have the same problem for every OPPO display HAL your vendor lacks.
- `99-7t-wfd-hwc-vds-sf.sh` / `99-8i-qti-display-extension.sh`: `debug.sf.enable_hwc_vds` (Miracast), not smoothness.

## 4. CPU, scheduler, kernel

Idea of all fixes here: put the few threads that decide the frame on big cores, and make sure big cores are awake. Stock
OPPO does this with its UX scheduler (`sched_assist`, `im_flag`, URCC). The Xiaomi kernel does not have all of it.

### 4.1 Composer HAL on the big cores (step `99-c7-composer-big-backpressure.sh`; BUGS 273)

- Symptom: late-frame chains. 24 of 34 chain starts were a slow HWC validate (up to 3.5 ms) on CPUs 0-3.
- Fix: `port-rom/pipa_port/composer_big.sh` runs `taskset -a -p 70 <composer pid>` (CPUs 4-6) each time the service
  starts; `pipa_port.rc` triggers it with `on property:init.svc.vendor.qti.hardware.display.composer=running`. Needs the
  SELinux rule `maintainer/sepolicy/rules_c7_system_ext.cil` (setsched on `hal_graphics_composer_default`). Switch:
  `COMPOSER_BIG_CORES=0`.
- Measured: validate p99 3.55 -> 1.0 ms; late frames 437-488 -> 139-186; scroll hitches per fling 1.15/0.75 -> 0.40/0.50.
- Alioth notes: service name and SELinux type of the composer may differ on the alioth vendor. Check `getprop | grep
  composer` and `ps -AZ`. Core numbering is the same on SM8250: 0-3 A55, 4-6 A77 gold, 7 A77 prime.

### 4.2 SurfaceFlinger main thread and RenderEngine on CPUs 4-7 (steps `14-2l-sf-big-cores.sh`, `99-d2-sf-big-cores.sh`; BUGS 276)

- Symptom: in rapid open/close 14 of 16 late SF frames had the SF main thread on a little core: the commit took 5-7 ms
  instead of 1.1-1.3 ms, composition started about 6.5 ms into the 13.3 ms budget, GPU finished 1 ms late.
- Root cause: stock OPLUS SF tags its threads for the OPLUS UX scheduler (`im_flag` 1 main, 3 RenderEngine). The Xiaomi
  kernel source has no `sched_assist` im_flag support.
- Fix: `port-rom/pipa_port/sf_big.sh`, started from `pipa_port.rc` on `init.svc.surfaceflinger=running`:
  `taskset -p f0 <sf pid>` and the same for the `RenderEngine` thread (it appears a moment after the service, the script
  retries for 10 s). SELinux: `rules_d2_system_ext.cil`. Switch: `SF_BIG_CORES=0`.
- Earlier version (2l): kernel scene `SA_GPU_COMPOSITION` (bit 8 of `kernel.sched_assist_scene`) keeps SF and RenderEngine off
  the little cores; heavy-run result then: SF dropped frames -58 %, GPU-deadline misses -52 %. Our kernel is based on the
  OPPO UI First code, so it has this. If your Xiaomi kernel has no `sched_assist`, use `taskset` as in d2.
- Measured (5 interleaved rapid runs each, same warm system): hitches per open/close 0.43/0.34 -> 0.12/0.07.
  CPUs 4-6 vs 4-7: 0.21/0.10 vs 0.15/0.02, so keep 4-7.
- Alioth notes: this is the single cheapest fix and should carry over almost 1:1.

### 4.3 Prime core unparked while the screen is on (step `99-c8-prime-screen-on.sh`; BUGS 271)

- Symptom: Rich animations missed refreshes although the GPU was not saturated; launcher "App Deadline Missed" 406
  frames in a run.
- Root cause: Xiaomi `post_boot` sets `core_ctl` `min_cpus 0` for cpu7 and nothing in ColorOS raises it. Sampling: the
  prime core was parked about 89 % of an open/close, only 2 big cores active, the launcher UI thread spent 64 % of its
  long-frame time on A55 cores (RenderThread 44 %). Short launch/scroll boosts unpark them only briefly.
- Fix, `pipa_port.rc` (event driven, no polling):

```
on property:vendor.post_boot.parsed=1 && property:debug.tracing.screen_state=2
    write /sys/devices/system/cpu/cpu7/core_ctl/min_cpus 1
on property:sys.boot_completed=1 && property:vendor.post_boot.parsed=1      # screen_state is empty until the first screen change
    write /sys/devices/system/cpu/cpu7/core_ctl/min_cpus 1
on property:debug.tracing.screen_state=1   # also 3 and 4
    write /sys/devices/system/cpu/cpu7/core_ctl/min_cpus 0
```

  SELinux: `rules_c8_system_ext.cil` (init writes `sysfs_devices_system_cpu`; without it the write is silently denied: the
  first two test builds had it only set by hand).
- Measured (2x20 open/close, Rich + blur): prime min 1 + big min 3: open 6/6, close 0/0 hitches (before 8-9 / 2); launcher long
  frames 1242 -> 602; A55 share of long frames 64 % -> 6 %. Big min 3 alone: no gain. Idle cost: static screen 60 s with
  cpu7 on = 97 % in power collapse, 0.11 s busy, about 2 wakeups/s.
- Also tested, no gain: big cluster `min_cpus` 3 instead of vendor 2 (BUGS 276), core_ctl "all cores online".
- Alioth notes: check `cat /sys/devices/system/cpu/cpu7/core_ctl/min_cpus` after boot on the Xiaomi alioth vendor. If it
  is 0, do the same. Guess: the Poco F3 has the same QTI post_boot lines, so it will look the same.

### 4.4 kswapd off the prime core, cpuctl extension (steps `20-2r-kswapd-pen-once.sh`, `99-c2-sf-offsets-cpuctl.sh`; BUGS 257)

- 2r: `KSWAPD_NO_PRIME` pins kswapd (zram compression) to CPUs 0-6. It had used 19.7 s of 60 s on the prime core. Launcher
  frames > 120 ms: 21 -> 4.
- c2: `sys.oplus.cpuctl_extension=true` in `pipa_port.rc` at post-fs-data. Stock sets it when the OPPO `reserve1` partition has
  a bad magic (our case: the partition does not exist). It puts SystemUI, display (SF + composer) and mem (kswapd) in the
  OPPO cpuctl groups. Stock-correct, no measurable gain, kept for stock behaviour.
- Alioth: same logic; your device has no OPPO `reserve1` partition either.

### 4.5 Kernel items (`docs/KERNEL.md`, BUGS 3d, 266)

- Freezer: OPPO's `hans` daemon needs the OPPO netlink channel 29. Without it Hans turned off and vetoed the AOSP
  freezer, so no app was ever frozen. Fix in kernel walt-r6 (OPD2101 Hans driver + uname exemption; BUGS 16).
- `hi3`: `gpu_comp_static=1` (GPU composition setting of the OPPO code).
- `hi8` / `hi10`: MDP clock and bandwidth boost on a refresh-rate change (no underruns, no white flash; BUGS 48).
- `hi19t` / `hi19u` VRR switch timing, see section 7.
- `hi20a`: `/proc/<pid>/reclaim` (OPPO Osense idle compression) held the app's mmap lock for its whole walk; an app open (startActivity, WM lock held) waited up to 962 ms in D state. The walk now stops when the lock is contended (`mmap_lock_is_contended`); app opens 99-214 ms (BUGS 295). Alioth: same QCOM 4.19 `task_mmu.c`.
- Sysctls the OPPO perf HAL writes (`kernel.slide_boost_enabled`, `input_boost_enabled`, `frame_rate`,
  `cpu_multi_thread`, `sched_assist_scene`) must be labelled in SELinux or the scene engine does nothing (section 6).
- The 4.19 WALT kernel does not take uclamp boosting well (section 9, ADPF).

## 5. GPU and graphics stack

### 5.1 HWUI Vulkan for every app (step `99-c9-hwui-vulkan-apps.sh`; BUGS 274)

- Symptom: during fast app switching, OpenGL apps cost the launcher and SF GPU time (launcher `queueBuffer/waitForever`
  +30 %).
- Root cause: step `99-6s-hwui-coloros-split.sh` had put apps on OpenGL (only launcher, SystemUI, camera, wallpapers on
  Vulkan). Stock OPPO (donor vendor and the user's phone) sets `ro.hwui.use_vulkan=true`; libhwui then uses skiavk for
  every app except gpuservice's "Switch2SkiaGL" list (empty on the donor).
- Fix, vendor `build.prop`: `ro.hwui.use_vulkan=true`.
- Measured (rapid test, x4): SF janky per open/close GL 1.61/3.62 -> Vulkan 1.17/2.14; visible hitches 0.62/1.25 -> 0.49/0.82.
  A YouTube feed scroll was equal (0.05 vs 0.00-0.10).
- Risk: a video colour bug in Vulkan HWUI (old port report). It was fixed by a patched `vulkan.adreno.so`. Check video apps
  (Gallery, YouTube). Alioth: Xiaomi's own Vulkan driver may differ: test video colours first.

### 5.2 gpuservice guard (step `10-2h-gpuservice-guards.sh`)

- Not speed but crashes: OPPO's gpuservice extension used its PreCacheService before `GpuMem::initialize()` ended (30 s wait
  when the kernel has no `gpu_mem` tracepoint) and crashed for every app that started EGL in that window. Fix: null guards
  (`maintainer/patch_gpuserviceext.py`). If your kernel has the tracepoint you do not see it.

### 5.3 GPU composition is mostly stock and limited by hardware (BUGS 264, 267, 286)

Do not spend time here; this is what was found:

- Rounded app windows, Task caption and the starting surface are CLIENT (GPU) composed: OPLUS SF clientType BLUR |
  ROUNDEDCORNER (OPLUS superellipse corners). The display HW has no per-layer rounded corners. Cheap on its own (SF GPU job
  0.68 ms).
- Full-screen GPU frames in open/close (all 55 of 55 in one trace) always have `SurfaceView[Taskbar]` with a background blur
  radius 42-800 on screen (launcher taskbar sliding in/out). A blur layer forces everything below to the GPU (3.8 ms at
  670 MHz). Result: 2-3 late GPU frames per 40 open/close. Options were weighed (skip faint blur, pre-blurred strip,
  plain pill), all look wrong or gain little. Kept stock (BUGS 267). On a phone there may be no transient taskbar, so
  this may not exist on alioth (guess).
- Downscale limit: HW scaler 4x max (MAX_DOWNSCALE_RATIO 4), so the first frames of an open from a small icon are GPU.
- Unlock to home with the OneShot clock handoff: GPU busy 605 of 700 ms, about 60 fps (BUGS 286). Without the big clock
  unlock runs at full rate. Live blur and SystemUI blur are not the cause. No ROM fix that keeps the look.
- GPU clock floors and bus boosts: see section 9. The perf HAL already boosts GPU on touch (490 MHz) and launch (670 MHz,
  5 s).
- Lower resolution (BUGS 196, steps `99-db-low-resolution.sh`, `99-dc-low-res-gesture-zones.sh`, `99-dd-low-res-sidebar.sh`):
  the stock ColorOS "fake resolution" switch (forced WM size + density, 1440x2304 at x0.8). Rich heavy run 2.4-3.1 % ->
  1.1-1.2 %. SF still composes at the native size. It is an option for the user, not a default. Real framebuffer scaling
  failed (see section 9). The step needs `oplus.software.display.wm_size_resolution_switch_support` and
  `sys_resolution_switch_config.xml` with your panel width. On a 1080x2400 phone the ratio will not matter as much (guess).

## 6. Perf HAL, OPPO scene engine, thermal boost

### 6.1 Perf HAL state as on the Xiaomi stock vendor (step `99-c4-perf-hal-stock.sh`; BUGS 263)

The QTI perf HAL (`vendor.qti.hardware.perf@2.2`) of a ported vendor ran with four gaps:

1. `/data/vendor/perfd` was never created (the port vendor `init.qcom.rc` lost the stock lines): no `sf_pid`, `current_fps`,
   `default_values` (100x "Cannot open/create SF pid file"). Restore the stock lines, including `rm default_values` at boot.
2. Every launch boost failed its PM QoS lock: `/dev/cpu_dma_latency` was `system:system 0664`, the HAL runs as root without
   `dac_override` -> EACCES. Make the owner root and keep the system group write (0664).
3. The learning module had no `/vendor/etc/lm` features. Copy the stock Xiaomi files (`libadaptlaunch.so`,
   `libappclassifier.so`, `libmeters-ns.so`, `AdaptLaunchFeature.xml`, `AppClassifierFeature.xml`) from the Xiaomi vendor.
4. UFS clock scaling does not exist in the kernel (no `clkscale_enable`): mark that resource unsupported to stop failure logs.

Alioth notes: check `logcat | grep -i perf` after boot for the same four symptoms. The files in 3 are Xiaomi OS 2 files
for pipa; take alioth's from the alioth stock vendor.

### 6.2 OPPO perf HAL as scene engine (step `99-7e-perfhal-scene-engine.sh`; BUGS 113) and SELinux (`87-5h-selinux-boost.sh`, `99-6w-selinux-perfhal-nandswap.sh`)

- The OPPO part of the perf HAL (UI First) writes scene, boost and frame_rate nodes. They were plain `proc` and denied.
  `rules_7e_system_ext.cil` labels `/proc/sys/kernel/{slide_boost_enabled,input_boost_enabled,frame_rate,cpu_multi_thread}`;
  `rules_7e_vendor.cil` lets the HAL write them. Giving only the scene node was worse (its other writes failed and it
  cleared SF's scene bit); all together keeps bit 8 and adds LAUNCH/ANIM.
- 5h: allow the HAL to mark `system_server` and `cameraserver` threads as UX (`ux_state`), and frame boost hints for
  permission dialogs, photo picker, media provider.
- 6w: allow the HAL to pause hybridswapd during launches (`hybridswap_swapd_pause`).
- Measured A/B after reboot (two traced_heavy runs each): SF Stuffing 68/30 vs 105/174; long DRM commits 1953/2398 vs 2222/2602 ms.
- Method for any denial: `logcat -d | grep avc`, add the rule in a `.cil`, test `secilc` on the device, check that the
  neverallow count does not rise.

### 6.3 libdolphin (step `99-c5-dolphin-perf-ready.sh`; BUGS 262)

- QTI's SurfaceFlinger perf extension stayed off ("perf-hal not ready (rc=-1), retry in 1s" forever). Its probe is
  `perf_hint(0x109E)`, and pipa's `perfboostsconfig.xml` has no 0x109E entry. Add an inert entry (cluster 0 max-freq cap lifted
  for 1 ms, once at boot). Result: "[Dolphin Enable: 1]", SF frame/touch tracking and low-latency locks active. Per-app
  features that newer HALs push through AIDL perf2 (QuickTouch, frame rescue) stay off.

### 6.4 Thermal boost node (step `99-d6-perf-thermal-boost.sh`; BUGS 282)

- The perf HAL sends launch/scroll boosts to Xiaomi's `mi_thermald` by writing
  `/sys/class/thermal/thermal_message/boost` ("boost:1 cpu0:1804800 cpu4:2419200 cpu7:2457600 cpumask:ff", then "boost:0").
  SELinux denied every write (about 1200 `avc` per session), so a warm tablet throttled launches.
- Fix: `rules_d6_system_ext.cil`: allow `vendor_hal_perf_default` to write `sysfs_thermal`. Verified: node shows `boost:1`
  during a launch and `boost:0` after.
- Game thermal profile (step `91-5l-game-thermal-scene.sh`): `mi_thermald` picks its profile by
  `/sys/class/thermal/thermal_message/sconfig`. HyperOS sets it from PowerKeeper, ColorOS does not (stayed -1, CPU caps from
  38 C skin temperature, also in games). The helper app detects a foreground game (UID importance listener, no polling)
  and `service.sh` writes sconfig 20 (no CPU caps below 46 C skin) and -1 again otherwise. Profiles measured: 20 / 13 / 10
  = caps from 46 / 48 / 51 C.
- Alioth: `mi_thermald` and `thermal_message` exist in Xiaomi kernels, so this likely applies. The alioth sconfig numbers
  may differ (guess): measure them.

### 6.5 Power HAL boosts

- On pipa the boosts come from the vendor power HAL (lineage libperfmgr, `vendor/etc/powerhint.json`): INTERACTION = CPU +
  GPU floor 490 MHz about 2 s per touch, LAUNCH = CPU/GPU max 5 s. Nothing touches `soc:qcom,gpubw`. A bus-floor draft
  (`maintainer/port/drafts/9k-gpu-bus-boost.sh`) was within noise; not shipped.

## 7. Refresh rate and display mode switches

pipa is an LCD that changes rate by porch; stock OPPO tunes its config for LTPO OLED phones (adfr), where a switch costs
nothing. Each mode change makes SF re-time VSYNC ("ModeChange in progress"). Real jank was 18 % of frames within +-100 ms
of a switch vs 5 % elsewhere (BUGS 163, step 8r).

| Step | BUGS | What | Measured |
|---|---|---|---|
| `99-6r-refresh-stock-144.sh` | 110 | Stock OPPO per-app refresh rules; 144 Hz column added (`-4` on every 4-column rule); touch-idle `darkmode_enable: true` (pipa is LCD, no OLED flicker guard needed) | Auto = OPPO behaviour |
| `99-8r-smooth-refresh.sh` | 110, 163 | `refresh_rate_config.xml` `animatingDelayTime="300"` (keep animation rate 300 ms after a transition); Auto column 90/60 -> 120 Hz except video apps (keep 60) and office apps (BUGS 109 jank at 120); `oplus_vrr_config.json` touch_idle timeout 2500 -> 3500 ms | switches in the 300 ms after a transition 6 -> 0; power 4.51 vs 4.53 W |
| `99-9r-auto-refresh-120.sh` | 210 | `defaultRateId` Auto column 0 -> 3 (120). `defaultMaxRate` stays 144 (caps app requests, app-switch boost) | home runs at 120 in Auto |
| `99-9s-lockscreen-refresh.sh` | 210, 212 | Feature `oplus.software.lockscreen.enable.config_refresh_rate` so the keyguard uses the SystemUI rule (120 Auto/High, 144 in FPS Max) instead of `maxrefreshsettings` 4 | no 144 -> 120 switch at unlock |
| `99-c1-vrr-emit-events.sh` | 251 | `oplus_vrr_config.json` touch_idle `"ignore_emitevent": false`: apps are told about the idle drop to 60 Hz. With true, Chromium kept 120 Hz timing at 60 and showed 24 fps video at 20 fps | 24/25/30 fps video at full rate |
| `99-c3-vrr-content-gap.sh` | 259 | `content_gap_ms` 800 -> 2000 (touch_idle timeout stays 3500). After an animation the panel stays up 2 s | shade close hitches 1.53 -> 0.27; touch to first moving frame 55 -> 34 ms |
| `99-9l-bgmi-refresh.sh` | 175 | per-game rule (BGMI like PUBG), not smoothness | - |

### 7.1 Kernel: switch from 60 Hz waited a whole frame (kernel walt-hi19t / hi19u; BUGS 266)

- Symptom: the first touch after idle cost one extra 60 Hz frame; present gaps after idle were 32-38 ms, 16.6, then 8.3.
- Root cause (Xiaomi display driver `sde_encoder_kickoff`, panel with `DSI_MODE_FLAG_VRR`): `sde_encoder_vid_wait_for_active`
  busy-loops under `panel_lock` until the line counter is inside a window (vsync + back porch to 3/4 of active). The 60 Hz
  mode is the 120 Hz timing + long front porch, so SF's commit (about 2 ms before the vsync) always fell in the front
  porch: wait for the next frame. In hi19t the window used the new mode (wrong).
- Fix (hi19u): `active_mark_region` accepts the front porch, and the window is the CURRENT frame length (`vtotal * new_fps /
  last_fps`; DSI timing is double buffered). Result: no busy wait, switch frame on screen at +9.4 ms, gaps 16.6, 16.4, 8.3
  instead of 33, 8. No underruns. The user checked for flicker or tear: none.
- Not done: 60 -> 144 still takes about 30 ms, because Xiaomi's `PEN_CLEAR` DCS command waits a frame (BUGS 266). Dropping the
  vblank wait (hi19v) gave nothing and was reverted.
- Alioth notes: this is a pipa video-mode panel issue. A phone AMOLED in command mode switches in a different way (guess:
  DSI command mode with TE, and VRR through DCS commands; no busy wait of this kind). First check with
  `maintainer/perfetto/switch_run.sh` whether the same 30+ ms gap exists. If it does, look at your kernel's
  `sde_encoder_phys_cmd`/`sde_encoder` kickoff path, not at this code. A real LTPO-like AMOLED may not need most of the
  table above (guess).

### 7.2 Notes on the table

- OTI = OPPO touch idle (`oplus_vrr_config.json`). SF dumps it with `dumpsys SurfaceFlinger --oplus`.
- Rule of thumb that paid off: keep rate switches rare. Every 60 <-> 120 switch costs a frame on a panel that is not
  seamless. The 144 Hz mode on pipa is a user choice (FPS Max), Auto stays at 120.

## 8. Animations and blur defaults

OPPO has an animation "tier" (`persist.sys.oplus.anim_level`): 1 = ColorOS full effects, 2 = Rich, 3 = Fast/Smooth (stock
for weaker devices). Heavy-run numbers on pipa: tier 3 = SF dropped 2.7 -> 0.3 %, GPU deadline misses 116 -> 10; tier 2 =
1.5 % at the time (step 2s); in 2026-11 with Rich + blur 2.4-3.1 % before the section 3 and 4 fixes.

| Step | BUGS | What | Notes |
|---|---|---|---|
| `21-2s-anim-tier.sh` | - | `persist.sys.oplus.anim_level` from global `pipa_anim_level`, default 3; helper tile | first default |
| `19-2q-loop-cpu-defaults.sh` | 3a | Once-per-install defaults: window blur off (`disable_window_blurs`; A/B -25 % dropped frames, -35 % SF GPU misses), material blur off, animation scales 0.8 (later back to 1.0) | the blur-off defaults were later replaced by d9 |
| `86-5g-blur-tier3.sh` | - | `debug.systemui.gaussblur_level=2` (SystemUI blur at every tier) and launcher app feature `com.oplus.blur.support_upgrade_anim_material_blur` | ColorOS turns blur off at tier 3 in these two places |
| `99-7q-anim-level-default.sh`, `99-b7-anim-level-my-product.sh` | - | Set `persist.sys.oplus.anim_level=3` in system_ext AND my_product `build.prop` (my_product loads later and sets 1). A default of 1 at first boot made the launcher restart and broke the home gesture | set the default in the LAST loaded prop file |
| `99-7x-live-blur-tile.sh`, `99-8s-helper-2.8-anim-apply.sh` | 164, 165 | "Live blur" switch (global `pipa_live_blur`, helper app); changes apply after "Apply" (launcher restart), not at once | live shade blur re-blurs 60x/s: SystemUI janky 21 % vs 4 % static (video behind QS) |
| `99-d9-rich-liveblur-default.sh` | - | Default look = Rich (tier 2) + live shade/QS blur, set once per install; helper "Reset" returns to it | the maintainer's setup after the smoothness fixes; user can pick Smooth / static |
| `24-2v-blur-face-rotation.sh` | - | `animationBlurrySwitch=0` in first-boot defaults (ColorOS writes 1 itself before the service runs) | |

- Why the default could move from Smooth to Rich: sections 3-5 removed most CPU-side misses; what is left in Rich is GPU
  composition of blur and rounded corners (BUGS 195, 267).
- SystemUI reads blur level and tier once at start. A change needs a SystemUI restart or reboot. Without a value at first
  boot SystemUI started at tier 1 until the next reboot (7q).
- Shade open (BUGS 260, 269) and QS to Settings (BUGS 261, 268) have one hitch from SystemUI's first frame (35 ms of CPU
  work in OPPO code). Not fixable in the ROM; a touch boost saves 1.5 ms at most.
- Alioth: the phone has a smaller GPU load at 1080p, so Rich + live blur may be smooth by default (guess). Keep the same
  file edit locations (`my_product/build.prop`, `system_ext/etc/build.prop`).

## 9. Tried and did NOT help, or was reverted

| Idea | Result | Why / where |
|---|---|---|
| SF offset +1 ms (all) | open/close GPU frames late (92 %), user: "laggy af" | 0 early presents but +1 frame latency; BUGS 272 |
| SF offsets -4 uniform, -6.5, early-only -5, early app -3, mixed late -2.5 / early -5 | worse in rapid or slow tests | BUGS 275 |
| `debug.sf.hwc.min.duration` (2 ms, -1 ms, -4 ms), `debug.sf.unipresent.async` | no effect on early presents | vendor display libs have no ExpectedPresentTime; fixed by patch d3 instead |
| `debug.sf.enable_gl_backpressure=0`, SF framebuffer depth 4, 4 buffers + GL back pressure off | no change or worse | port keeps 3 buffers + 1 |
| RenderEngine `skiavkthreaded` | worse (rapid 0.51/0.90) | BUGS 275 |
| SkiaGL for launcher | no gain | `docs/SM8250-FINDINGS.md` section 7 |
| Pixel-style ADPF hint sessions (powerhint.json AdpfConfig, uclamp 162-480) | worse (0.58/0.46 vs 0.34/0.10) | uclamp boost does not suit the 4.19 WALT kernel as tuned; BUGS 277 |
| `uclamp_boost` pct 40 for the shade first frame | no change | BUGS 260 |
| GPU min clock 525 MHz, gpubw floor, GPU 670 at INTERACTION | no gain or within noise | BUGS 195; the power HAL already boosts on launch |
| `ro.surface_flinger.max_graphics_*` 1440x2304, `vendor.display.fb_width/fb_height` | zoomed picture; HWC resets the framebuffer on every mode change | no destination scaler for this panel (LM split + DSC); BUGS 196 |
| `debug.sf.latch_unsignaled` (AOSP props) | no effect on OPLUS SF | use the OPLUS prop (3.2) |
| Raising the SDM bandwidth limit 4400 -> 5300 | no change, doubled GPU misses | BUGS 267 |
| `debug.sf.enable_layer_caching=1` | screen glitch in Settings | 2m |
| `debug.sf.disable_backpressure=0` alone (before composer pin) | one-frame flash after close once | needs 4.1 first |
| Big cluster `min_cpus` 3, core_ctl all online | no gain | BUGS 271, 276 |
| Taskbar off | removes launcher hitches (8 -> 0) but user wants the taskbar | BUGS 3 |
| Removing blur layers in the launcher taskbar (skip faint, pre-blurred strip, plain pill) | pops or little gain | BUGS 267 |
| `debug.systemui.gaussblur_level=4` for unlock | smooth but drops clock handoff and blur: "looks shit" | BUGS 286 |
| 144 Hz switch path (hi19v, no vblank wait after PEN_CLEAR) | no gain, reverted | BUGS 266 |
| Memory reclaim, thermal, brightness, colour matrix as the cause of the Dec 8 regression | ruled out | BUGS 265 |

## 10. Checklist for alioth

Do in this order. Each step is small and measurable.

1. Build the measuring setup first: `jank.cfg`, `traced_heavy.sh`, `frame_summary.py`, `open_close_run.sh`,
   `rapid_run.sh`. Make Perfetto start (remove any `traced.relay_producer_port=vsock` line if your kernel has no vsock).
   Record a baseline (3 runs).
2. Stop SF from blocking on missing OPPO HALs (`26-2x`, `patch_sf_waits.py`), and add gpuservice guards if it crashes (`10-2h`).
3. Product `build.prop`: SF offsets, `oplus.debug.sf.latch_unsignaled=0`, `debug.sf.disable_backpressure=0`,
   `predict_hwc_composition_strategy=1` (steps c2, c6, d1, c7).
4. Pin composer HAL threads to CPUs 4-6 and SF main + RenderEngine to 4-7, from `init` triggers on service start, with the
   SELinux `setsched` rules (c7, d2).
5. Keep cpu7 available with `core_ctl/min_cpus 1` while the screen is on (c8). Check the SELinux denial for init.
6. Perf HAL: `/data/vendor/perfd`, `/dev/cpu_dma_latency` owner and mode, `lm` feature files, 0x109E entry, thermal boost rule
   (c4, c5, d6, and the 7e/5h/6w SELinux labels). Check `logcat` for avc denials of the HAL.
7. Set `ro.hwui.use_vulkan=true` and test video colours (c9).
8. Check the refresh path: dump `oplus_vrr_config.json`/`refresh_rate_config.xml`, apply lockscreen and Auto rules (6r, 8r, 9r, 9s),
   touch-idle values and `ignore_emitevent` (c1, c3). Then run `switch_run.sh`; only if you see a kernel busy wait like
   BUGS 266, look at the DSI/sde kernel code.
9. Check the early-present problem: compare present fences with FrameTimeline. If the composer has no ExpectedPresentTime,
   port patch d3 to your `surfaceflinger` binary (the offsets differ per build).
10. Set the default animation tier and blur once per install (7q, b7, 5g, d9) and test first boot after a clean flash.
11. Repeat A/B runs at least 4 times, interleaved, warm. Ask for a feel test before shipping a timing change.
12. Rollback for everything above: drop the step, or set `SF_BIG_CORES=0` / `COMPOSER_BIG_CORES=0` in `config.prop`.

Everything in "alioth notes" that says "guess" is not tested. All numbers are from pipa (LCD, 60/90/120/144 Hz, 11 inch).
