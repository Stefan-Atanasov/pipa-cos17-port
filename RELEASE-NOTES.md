# ColorOS 17 for Xiaomi Pad 6 (pipa) — v13

Maintainer build by Stefan-Atanasov, based on 梦归zzz's beta4 port. Tested on one device (8 GB). Back up first.

Release date 2026-12-18. Build: ROM **pt242** (`port.sh` up to step ds), kernel **walt-hi20b**. Donor: OPPO OPD2515
`17.0.1.201(CN01)` (C.09, with the launcher hotfix Patch01); pipa vendor/odm/firmware from beta4. Root: **SukiSU Nova
3.0.0** (builtin; manager `com.sukisu.nova`).

## v13 (2026-12-18, new PC package + update over the air)

- **From v12.5, v12.4, v12.3, v12.2, v12.1, v12 or v11:** Pipa Helper > **Updates** > **System update** installs a small
  update (one restart, apps and data stay). From older versions: the full update over the air.
- **New PC package v13** for a clean install (or an update from v9.x/v10.x with "keep data"). It replaces the PC package
  v12 as the base: flash v13, no extra update needed.
- v13 = v12.5 + the status bar fix below. Everything from v12.1 to v12.5 is included (see their notes below and the
  changelog).

What is new:

- **Thinner status bar, like stock OPPO tablets** (step ds, BUGS 325). The status bar was 40dp high (74 px at Standard,
  Medium display size), which looked thick. It is now 32dp (59 px at Standard Medium, 74 px at High Medium). Tested at
  Standard and High, display size Small/Medium/Large, portrait and landscape: clock, icons, battery and the Fluid Cloud
  capsule fit; home screen, Settings, notification shade and quick settings look right. 24dp and 28dp were tried and
  rejected (the Fluid Cloud capsule gets cut).

Tips for things testers reported (not port bugs, stock ColorOS behaviour; see KNOWN-ISSUES):

- **Wi-Fi turns off after 30–40 min locked:** ColorOS "Sleep standby optimization". Settings > Battery > More settings >
  turn it off, or turn on "Keep notifications active while asleep".
- **Lag with Adaptive battery on:** it turns on Power saving at 20 %, which drops the screen to 60 Hz. Keep Adaptive
  battery off or charge above 20 %.
- **Play Store / Google account fails with a Private DNS set:** try Private DNS off or another DNS provider.

## v12.5 (2026-12-16, update over the air only)

- **From v12.4, v12.3, v12.2, v12.1, v12 or v11:** Pipa Helper > **Updates** > **System update** installs a small update
  (one restart, apps and data stay). From older versions: the full update over the air, or the PC package v12 and then
  this update.
- No new PC package: the PC package v12 stays current for a clean install.

What is new:

- **Screen resolution Standard (2304×1440) now looks like High, only sharper or lighter** (step dr, BUGS 324). Before,
  apps that size their layout by the screen's physical size (Gboard, OPPO Gallery dialogs, the lock screen clock) saw an
  8.8" screen at Standard instead of the real 11" and switched to bigger, phone-like layouts: Gboard lost its tablet
  layout (Tab and arrow keys), dialogs grew. Standard now reports the real pixel density for 2304×1440 (247 ppi, like
  the stock OPPO resolution switch), so these apps use the same layout at both resolutions. High is unchanged.

## v12.4 (2026-12-16, update over the air only)

- **From v12.3, v12.2, v12.1, v12 or v11:** Pipa Helper > **Updates** > **System update** installs a small update (one
  restart, apps and data stay). From older versions: the full update over the air, or the PC package v12 and then this
  update.
- No new PC package: the PC package v12 stays current for a clean install.

What is new:

- **Smooth 60 Hz screen recording default + Pipa Helper refresh rate toggle** (step dq, BUGS 305). The donor (SD 8
  Elite) set screen recording to 120 Hz, which overloaded Adreno 650 during 2K High recordings and caused saved-video
  freezes up to 165 ms. Screen recording now defaults to **60 Hz** (matching OPPO's stock Snapdragon 870 setting: 0
  freezes >50 ms in live testing at 1440×2304 31 Mbps with live blur). Want 120 Hz during recording? Switch anytime in
  **Pipa Helper > Display & Effects > Screen recording refresh rate** (`60 Hz (smooth video, default)` / `120 Hz`,
  applies immediately and persists across reboots). Third-party screen recorders are unaffected.
- **Boot animation fixed at Low resolution and on mid-boot rotation** (step dp, BUGS 205). `services.jar` now holds
  display projection changes while the boot animation is running, preventing both the 1.25× shifted/enlarged logo at Low
  resolution (1440×2304) and mid-boot landscape-to-portrait clipping / lockscreen strip glitches during OTA updates.
- **Complete Battery report & Collect logs output with 0 SELinux denials** (step do, BUGS 317). Fixed `battery_report.sh`
  to read Android 17 binary ABX settings via `settings get` and redirect `dumpsys`/`wm` output cleanly, and added the
  missing SELinux rules so `battery.txt`, `batterystats.txt`, display size/density, suspend stats, CPU frequency floors,
  and GPU residency populate in enforcing mode.
- **No more background `logd-reinit` loop with LSPosed** (step do, BUGS 184). `service.sh` now applies `persist.log.tag`
  only once at boot and when you actually toggle the Verbose logs switch, instead of fighting `lspd` on every unrelated
  setting change.
- **Pipa Helper 4.9:**
  - **Russian UI + automatic first-boot language** (BUGS 323): full Russian translation (`ru`, 345 strings) alongside
    English and Simplified Chinese (`zh-CN`). On first boot, Pipa Helper follows the system language if Russian or
    Chinese, otherwise English; switchable anytime in **System & Support > Language**.
  - **Screen recording refresh rate** picker in **Display & Effects > Display & Interface** (`60 Hz` / `120 Hz`).

Known issues (v12.4): Game Turbo's "High" resolution does not raise a game above Low (use High or Auto select in
Settings).

## v12.3 (2026-12-15, update over the air only)

- **From v12.2, v12.1, v12 or v11:** Pipa Helper > **Updates** > **System update** installs a small update (one restart,
  apps and data stay). From older versions: the full update over the air, or the PC package v12 and then this update.
- No new PC package: the PC package v12 stays current for a clean install.

What is new:

- **Custom charging limit now holds on PD fast chargers** (step dl, BUGS 320). On USB-PD fast chargers, the charge pump
  could wake back up and charge past the 85 % limit to 99–100 %. The stop state now keeps the 100 mA cap active alongside
  `night_charging` and `battery_input_suspend` so the PD manager leaves fast charge and holds the limit (verified idle
  and during a 22-minute Valorant match on a PD fast charger with ~0 mA net battery current).
- **App open/close animations no longer get overly rounded ("stadium") corners after rotating** (step dm, BUGS 304).
  On tablets with Screen resolution switching enabled, `OplusLauncher` multiplied its cached corner radius by `1.6×` on
  each landscape rotation. It now always uses the short screen edge (`min(w, h)`) in both orientations and at both High
  and Low resolution.
- **Auto-brightness no longer stalls after light changes** (step dn, BUGS 322). Xiaomi's `android.sensor.light` is an
  `on-change` sensor that goes silent once lux settles (for example at `0 lx`), starving ColorOS's 2–4 s brightness trend
  window for 35–78+ s. Auto-brightness now reads `tcs3701`'s continuous 5 Hz stream (already shared with Adaptive tone)
  while the screen is on and unregisters immediately when the screen turns off.
- **Pipa Helper 4.8:**
  - **Chinese UI + in-app Language picker** (BUGS 302): full Simplified Chinese translation (`zh-CN`) alongside English,
    switchable inside Pipa Helper > System & Support > Language.
  - **Cleaner 3×2 Home layout:** Updates now has its own Home card; Display & Effects groups animation/blur, USB-C
    monitor, and the new **Volume bar side** option (Right default / Left, BUGS 237).
  - **Battery report** (BUGS 317): one-tap Start / Finish in System & Support > Bug reports to capture a redacted
    `batterystats` + CPU/GPU/suspend/wakelock bundle with %/h summary.
  - **Release version display** (BUGS 318): shows `v12.3 (pt234)` on Home, About, and Updates (and inside collected logs).
  - **Faster, more reliable Collect logs & helper actions** (BUGS 303, 306, 307, 309): parallel redaction (~8 s),
    stamp-first request checks so taps are never missed, `logcat` fallback if `-b all` returns empty, and direct
    Telegram support group links (`t.me/cosforpipa`).

Known issues (v12.3): at Low, the boot logo is shifted and larger for a moment (OPPO's boot animation); Game Turbo's
"High" resolution does not raise a game above Low (use High or Auto select in Settings).

## v12.2 (2026-12-10, update over the air only)

- **From v12.1, v12 or v11:** Pipa Helper > System > Updates > **System update** installs a small update (one restart,
  apps and data stay). From older versions: the full update over the air, or the PC package v12 and then this update.
- No new PC package: the PC package v12 stays current for a clean install.

What is new:

- **Scrolling in Chrome, Google and Instagram no longer turns into a tap** (kernel walt-hi20b, BUGS 299). When you
  stopped scrolling and started again, the screen switched from 60 straight to 144 Hz, and a panel command in that
  switch reset the touch chip: your finger was lifted for a quarter second and the start of the scroll became a tap.
  Chrome may use 144 Hz in Auto and in the 120 Hz setting, so it hit every browser user. The switch now waits for
  the point in the frame that Xiaomi's driver uses; the faster 60 -> 120 Hz switch from v12 stays.
- **Game Assistant performance mode really boosts** (BUGS 300). With Pro gaming / High performance selected for a
  game, the tablet now keeps higher minimum CPU and GPU clocks while that game is in front (the same moderate floors
  as Battery > High performance mode; thermal limits stay), and stops when you leave the game. In PUBG at 120 fps
  this cut the repeated frames from 7 to 1 in a test run. Before, the mode changed nothing.
- **Battery > High performance mode** works right after a restart too (it only started after the screen had been off
  once).
- **Screen attention** (Display > Keeps your screen on when you are looking at it) works (BUGS 298).

Known issues (v12.2): at Low, the boot logo is shifted and larger for a moment (OPPO's boot animation); Game Turbo's
"High" resolution does not raise a game above Low (use High or Auto select in Settings).

## v12.1 (2026-12-10, update over the air only)

- **From v12 or v11:** Pipa Helper > System > Updates > **System update** installs a small update (one restart, apps
  and data stay). From older versions: the full update over the air, or the PC package v12 and then this update.
- No new PC package: the PC package v12 stays current for a clean install.

What is new:

- **Screen resolution Low (80 %)**: Settings > Display > Screen resolution now offers High (2880x1800), Low
  (2304x1440) and Auto select (High, Low only for listed games), as on stock OPPO tablets. Low draws about 36 % fewer
  pixels: more headroom in heavy games, a little less power. Fixed for Low: the back swipe from the far screen edge,
  the size of the Smart Sidebar and of the Game Turbo panel, and the app icon at the end of the close animation (it
  was square for a moment).
- **App opens no longer freeze for up to 1 second** (kernel walt-hi20a). OPPO's background memory compression held a
  lock of the app while you opened it; it now stops at once when the app needs the lock.
- **Battery > High performance mode really boosts**: higher minimum CPU and GPU clocks while the screen is on (before,
  the switch changed nothing). Thermal limits stay.
- **Calls over Bluetooth (iPhone via O+ Connect): no more echo** for the other person. The tablet no longer tells the
  phone to switch off its own echo canceller.
- **Pipa Helper 4.6.** Screen resolution is now only in Settings > Display > Screen resolution: the Pipa Helper row
  (Effects) skipped OPPO's switch and could leave everything small (BUGS 297). Corrected build pt228 of the same day;
  who installed the first v12.1 (pt227) gets a small update. **System > Install from file** (since 4.5): Install an update zip from the tablet storage (for example a file
  from the download page), without a PC. The helper checks the file, installs it to the other slot and asks for one
  restart.
- The old "SukiSU Ultra" manager app (left over from earlier versions or app restores) is removed at each start; the
  root manager is SukiSU Nova.
- Kernel: an input boost timer that was never set up could crash the kernel when written (from the alioth port's fix
  list); it is set up at boot now.

Known issues (v12.1): at Low, the boot logo is shifted and larger for a moment (OPPO's boot animation); Game Turbo's
"High" resolution does not raise a game above Low (use High or Auto select in Settings).

## v12 (2026-12-10, smoothness release and Bluetooth calls)

- **From v11:** Pipa Helper > System > Updates > **System update** installs a small update (one restart, apps and data
  stay). From older versions: the full update or the PC package, as for v11.
- **PC package v12:** for a clean install or with a Linux dual boot. "1) Update" keeps your apps and data.

What is new:

- **Smoother animations everywhere** (BUGS 251-281). App open and close, Recents, the notification shade, scrolling
  and the refresh-rate switches had dropped frames. v12 gives the system the same timing and CPU placement as a stock
  OPPO device:
  - SurfaceFlinger (the screen compositor) has OPPO's stock time budget at 120/144 Hz and runs on the big CPU cores.
  - The display composer runs on the big cores, and the fastest core (prime) is available while the screen is on.
  - Apps draw with Vulkan, as on stock OPPO devices.
  - The compositor no longer starts a frame before the app has finished drawing it, and device-composited frames are
    shown at the right time after idle.
  - The QTI performance service runs as on the stock Xiaomi firmware (it was half set up), and its launch/scroll
    boosts now reach the thermal service.
  - Kernel walt-hi19w: the switch between refresh rates waits for the correct point in the frame (no skipped frame
    when you touch the screen after a pause).
  - Video in Opera and Chrome no longer stutters at 120/144 Hz and Auto.
- **Fewer background crashes:** Contacts no longer crashes in the background at every start, and an OPPO system
  service no longer crashes at midnight (BUGS 288).
- **Touch at 90 Hz: 180 touch reports per second, as on HyperOS** (was 90). The kernel now loads the touch firmware
  of the stock Xiaomi firmware (v25) instead of the older one in Xiaomi's kernel source (v18). Tip for games at
  90 fps: set the screen to 90 Hz (60 Hz = 120 touch reports, 90 Hz = 180, 120 Hz = 120).
- **New default look: Rich animations + live blur.** With the smoothness work, the full OPPO animations and the moving
  blur behind Quick Settings and the notification shade run smoothly. v12 turns both on once (also after the update).
  You can go back in Pipa Helper > Effects (Animation style: Smooth; Live blur off). **Pipa Helper 4.4.**
- **Calls over Bluetooth** (BUGS 285, GitHub issue #2). When the tablet answers a phone's call over Bluetooth (for
  example O+ Connect with an iPhone, or any phone that uses the tablet as a hands-free device), the call now has sound
  on the tablet speaker and uses the tablet microphone. Before, there was no sound at all. Xiaomi never set up this
  audio path on the Pad 6 (other Pad 6 ROMs have the same gap). Known limits: the volume keys do not change the call
  volume yet, and the other person may hear a slight echo. OPPO phones with O+ Connect still use the Wi-Fi call relay,
  as before.
- Fewer errors in the background: the charger service and the performance service no longer log errors every second.
- The automatic dark mode at sunrise/sunset works as on stock ColorOS (BUGS 279: no port change needed).

Known issues (also see v11 below): the lock-screen clock that flies to the home-screen clock widget at unlock can drop
frames (OPPO's animation is too heavy for the GPU; without the big clock widget on the home screen, unlock is smooth).

## v11 (2026-12-03, PC package and update over the air)

v11 moves the port to OPPO's newer system **17.0.1.201** (C.09). Almost every system file changes, so there is no
small update this time:

- **From v10, v10.1, v10.2, v10.3 or v10.4:** Pipa Helper > System > Updates > **System update** installs the full
  update (about 6.3 GB, one restart, apps and data stay). Use Wi-Fi. The first start after the update is long.
- **PC package v11:** for a clean install, for v9.x and older, or with a Linux dual boot. "1) Update" keeps your
  apps and data.

**Going back after v11 needs a clean install.** v11 raises the Android security patch level. The tablet's key store
follows it, so an older version (v10.x) cannot open your data after v11. If you flash an older version without a
wipe, the tablet stays at the Mi logo for some minutes and then starts TWRP: flash v11 again (your data is still
there; if it starts TWRP once more, choose Reboot > System) or do a clean install.

What is new:

- **OPPO system 17.0.1.201** (C.09) instead of 17.0.0.104 (C.07), with OPPO's launcher hotfix 17.0.1.201Patch01
  (folder backgrounds, dock and page dots). All port fixes are moved to the new system.
- **OPPO app updates in Pipa Helper** (BUGS 247). Pipa Helper > System > Updates > **OPPO app updates** asks OPPO's
  update server (the same one the stock updater uses) for newer versions of OPPO's own apps, for example Clock,
  Calendar, My Files, Documents, Translate, Permission manager. Tap **Install**: the updates install in the
  background, as normal app updates.
  - Settings > Apps > (app) > uninstall the updates brings the ROM version back.
  - Apps that the port changes (launcher, SystemUI, Settings and others) are never updated this way.
  - With nothing new, the same tap shows "OPPO apps are up to date" and the list of OPPO apps with their versions.
  - Settings > About device > Version shows the **SOTA version** (OPPO's app update level), as on an OPPO device.
  - OPPO's firmware updates stay off: they are for the OPPO tablet, not for the Pad 6.
- **Floating windows in Recents fixed** (BUGS 246). With the default animations ("Fewer effects"), a floating window
  stayed big on top of the Recents cards. Now it shows as a card, and a tap opens it as a floating window again.
- **Pipa Helper 4.2: tidier System page.** Updates are at the top in 3 rows: **System update** (check and install in
  one row), **OPPO app updates**, **Check automatically**. Then Apps, External display, Bug report and About. About
  has a **Changelog** link. When you run a release, the installed version shows its name (for example "v11 (pt204)").
- **Updates with root modules:** the module pause of v10.4 now belongs to one update (BUGS 244). If you flash an
  older version again, the next update still pauses the modules.
- **Game Assistant 11.0.4** (was 10.44.6).
- Fewer error messages at each start (two OPPO services that do not exist on the Pad 6).
- **Home gesture works right after a clean install** (BUGS 248). After the setup wizard, the swipe home could do
  nothing until the first restart. The animation setting now applies from the first start, so the launcher does not
  restart during the setup; the lock screen also has its final animations from the first start.
- **Android security update shows the real date: November 1, 2026** (OPPO C.09, BUGS 249). Before, the port showed
  an older date (September 2026).
- Build: ROM **pt204** (new steps b1-b8; Pipa Helper 4.2), kernel **walt-hi18** (unchanged).

## v10.4 (2026-12-02, update over the air)

v10.4 comes as an update in **Pipa Helper > System > Updates** ("Install update", one restart, apps and data stay):
about 110 MB from v10.3, 200 MB from v10.2, 350 MB from v10.1 and 350 MB from v10. Any other v10-based build
gets the full update (about 6.3 GB).

- **Root modules no longer freeze the first start after an update** (BUGS 221). With modules such as NeoZygisk,
  Vector or LSPosed, the first start after an update could stop with a frozen screen (no touch). Cause: the modules
  block the background step that finishes the update (the "merge" of the new system).
  - Now the update turns your enabled KernelSU modules off by itself until the merge is done. Then it turns them on
    again, and Pipa Helper asks for **one more restart** to load them. Modules that you turned off yourself stay off.
  - **Update from v10.3 or older:** the first start of v10.4 turns the modules off and **restarts once by itself**
    (a few seconds after the boot logo). This is normal. From v10.4 on, the install turns them off before the restart,
    so there is no extra restart.
  - **The first start is long:** up to 10 minutes with no picture, and the restart above comes after it. Do not
    hold Power. If you flash v10.3 again after a v10.4 start, turn the modules off before the next update (BUGS 244).
  - You do not have to turn off modules by hand before an update any more.
- **Theme Store works when your phone shares its mobile data** (BUGS 232). OPPO's network sharing gives the tablet
  the phone's SIM country, and Theme Store showed "No Data" again with a non-China SIM. Now Theme Store always loads
  the China catalogue.
- **Theme Store "Install" loop fixed** (BUGS 242). If you removed Theme Store on v10.2, Settings showed "Install
  Theme Store" again and again. The update installs it again for you.
- **Pipa Helper 4.1: clearer updates** (BUGS 243). "Check for updates" now opens the install dialog directly:
  **Install now**, Release notes or Later. "Install update" is right below "Check for updates". The download page
  (PC package) shows only when this tablet cannot install the update over the air.
- **Pipa Helper 4.1: custom device identity for one app** (BUGS 240). Pipa Helper > Games > tap an app > Device
  identity > **Custom…**: enter your own Brand, Manufacturer, Device, Product and Model. "Fill from a profile" starts
  from one of the built-in profiles. Empty fields keep the real value; only this app changes.
- **Longer logs in "Collect logs":** the main log keeps up to 16 MB (minutes instead of seconds), so a bug report
  holds the moment of the problem.
- Build: ROM **pt195** (new steps a5-a9; Pipa Helper 4.1.1), kernel **walt-hi18** (unchanged).

## v10.3 (2026-11-29, update over the air)

v10.3 comes as an update in **Pipa Helper > System > Updates** ("Install update", one restart, apps and data stay):
about 190 MB from v10.2, about 340 MB from v10.1 or v10 (most of it is Mi Canvas). Any other v10-based build gets the
full update (about 6.3 GB).

**PC package v10.3** (2026-11-30): the same system for a flash from a PC. Use it for a clean install, to update
from v9.x with "1) Update" (keeps your apps and data), or with a Linux dual boot: the update over the air writes
slot A, where the Linux boot image is, so Pipa Helper does not install it then. The flash script writes boot and dtbo
only to slot B on "1) Update"; a Linux or UEFI image in slot A stays.

**Root users:** before you restart into the update, turn off the KernelSU modules that change the system start
(Zygisk Next, NeoZygisk, LSPosed or Vector, Scene, Uperf and similar). Turn them on again after the first start.

- **The touchpad of the keyboard cover works** (BUGS 233, kernel walt-hi18): the pointer moves, two-finger scrolling
  and OPPO's touchpad gestures work (for example: swipe up with 3 fingers = Home screen). Before, only clicks worked:
  the cover driver reported the touchpad 10 times too small.
  - **Pipa Helper > Keyboard > Touchpad settings** opens OPPO's touchpad page: touchpad on/off, tap to click, scroll
    direction, pointer speed and a guide to the gestures. The gestures are OPPO's own; you cannot give them other
    actions.
- **Theme Store works with any OPPO account** (BUGS 232). With an account from outside China (for example Hong
  Kong), Theme Store said "region mismatch" and showed "No Data". Now it always loads the China catalogue, as when you
  are signed out. Sign-in and paid themes do not change.
  - Theme Store is now a system app: you cannot uninstall it (you can turn it off in Settings > Apps).
  - A Theme Store update from the App Market replaces the fix. To get the fix back: Settings > Apps > Theme Store >
    uninstall the updates.
- **Mi Canvas** (Xiaomi's drawing app, 3.1.7) is included (BUGS 236). It installs by itself after the update. It is a
  normal app: you can uninstall it, and it does not come back.
  - Pens, eraser, lasso, ruler, shapes, text, images, export as image or PDF, PDF import, dark mode.
  - Pen buttons work in it: Pipa Helper > Pen > "Apps made for the Xiaomi pen" has Mi Canvas ticked (if you
    changed that list before, tick Mi Canvas yourself).
  - Not available: Xiaomi Cloud sync and the AI tools (they need a Xiaomi account). The panels are solid (the MIUI
    blur is not on ColorOS).
  - If you installed Mi Canvas from the Drive folder `apps/`: it is the same app, nothing changes.
- **Volume panel on the right side** (BUGS 237). OPPO put it on the left. To get the left side back (root):
  `su -c "setprop persist.oplus.software.audio.right_volume_key false"`, then restart.
- **Pipa Helper 4.0: USB-C monitor setting** (BUGS 231). Pipa Helper > System > External display > USB-C monitor:
  - **Extend** (default): a separate desktop with its own taskbar on the monitor. Use a mouse to control it (touch
    works only on the tablet).
  - **Mirror:** the monitor shows the tablet screen.
  - Unplug the monitor and plug it in again to apply.
- **No OPPO usage statistics and no ad services:** the OPPO statistics service (DCS, `com.oplus.statistics.rom`) is
  removed. The Android ad services (`com.android.adservices.api`, Privacy Sandbox) are turned off once; with root,
  `pm enable com.android.adservices.api` turns them on again.
- Build: ROM **pt192** (new steps 9z, a1, a2, a3, a4; Pipa Helper 4.0), kernel **walt-hi18** (hi17 + the touchpad
  size fix).

## v10.2 (2026-11-28, update over the air)

v10.2 comes as an update in **Pipa Helper > System > Updates** ("Install update", one restart, apps and data stay):
about 250 MB from v10.1, v10 or the first v10.1 build (pt181); most of it is the two restored apps. Any other v10-based build gets the full update (about 6.2 GB). There is no new PC package: for a clean
install, flash v10 and then install the update.

**Root users:** before you restart into the update, turn off the KernelSU modules that change the system start
(Zygisk Next, NeoZygisk, LSPosed or Vector, Scene, Uperf and similar). Turn them on again after the first start.

- **Theme Store and OPPO Music are back** (BUGS 230). The beta4 base removed them as bloat.
  - Theme Store: themes, icon packs and fonts (Settings and the home screen settings link to it).
  - OPPO Music: plays your local music files, with lyrics on the lock screen.
  - Both install by themselves after the update. They are normal apps: you can uninstall them.
- **Pipa Helper 3.9:**
  - **Check OPPO app updates** (System > Updates, BUGS 220): starts OPPO's app update check at once (normally it
    runs on its own schedule) and lists the OPPO apps that have an update. OPPO's update service downloads and
    installs them in the background, as on ColorOS. Apps that are not installed, turned off or already up to date
    are not listed.
  - **Update notifications:** a progress notification while an update installs, "installed, restart to finish" when
    it is done, and the reason when it fails. A tap opens Pipa Helper > System > Updates.
  - The "new version" notification opens the Updates page, where "Install update" is.
  - The restart dialog after an update tells root users which modules to turn off first (BUGS 221).
- **Floating windows:** 4 at the default Display size, 5 with a smaller Display size (Settings > Display > Display
  size, one step smaller is enough). This is OPPO's rule (5 windows only from 800 dp screen width). The v10.1 notes
  said "up to 5" without this condition.
- Build: ROM **pt189** (new step 9y: Theme Store and Music; Pipa Helper 3.9), kernel walt-hi17 (no change).

## v10.1 (2026-11-27, update over the air)

v10.1 comes as an update in **Pipa Helper > System > Updates** ("Install update", about 100 MB from v10, one restart,
apps and data stay). There is no new PC package: for a clean install, flash v10 and then install the update.

**Root users:** before you restart into the update, turn off the KernelSU modules that change the system start
(Zygisk Next, NeoZygisk, LSPosed or Vector, Scene, Uperf and similar). Turn them on again after the first start. With
these modules on, the first start can stay black (BUGS 221).

The first v10.1 (build pt181, online for a few hours on 2026-11-27) is replaced by build **pt183**. If you installed
pt181, Pipa Helper offers pt183 as an update too (about 100 MB).

- **Full OPPO tablet multi-window:** up to 4 floating windows at the default Display size, 5 with a smaller Display size (Settings > Display; OPPO allows 5 only from 800 dp screen width), and the four-finger gestures work (as on OPPO's large
  tablets):
  - Pinch out with 4 or 5 fingers: floating windows become a split view (2 or 3 apps); one floating window goes full
    screen.
  - Pinch in: a split view becomes floating windows again; a full-screen app becomes a floating window.
  - Keep the fingers about one hand wide. OPPO ignores the gesture when the fingers are spread too far apart.
  - Open a floating window: the "•••" handle at the top of an app > Floating window, or drag from a bottom corner.
- Why: v10 turned off OPPO's "panorama" mode to get 4 floating windows (OPPO allows only 2 on tablets with 8 GB RAM),
  and the gestures need that mode. v10.1 keeps the mode on and lets the 8 GB Pad 6 use OPPO's full tablet version
  (BUGS 216).
- **Recents with floating windows (fixed in pt183):** in pt181 the floating windows stayed on top of the Recents
  cards, and app switches could drop frames. OPPO's launcher and SystemUI have their own copy of the RAM test; pt181
  changed only the one in the system. pt183 changes all three: Recents shows each floating window as a card next to
  its app, as on OPPO tablets (BUGS 217).
- **Settings > About device:** a tap on the ColorOS card opens Pipa Helper > System > Updates and checks for a new
  version (BUGS 219). OPPO's own app updates (SOTA/SAU) keep running in the background as before.
- **Pipa Helper 3.8:** the app fits a floating window (BUGS 218).
- After the update, Android compiles the changed apps at night while charging. Pipa Helper > System > Optimise apps
  does it at once (smoother Recents and app switches right away).
- Build: ROM **pt183** (steps 9v + 9w instead of 9t), kernel walt-hi17 (no change).

## What's new in v10 (since v9.3)

Update from v9, v9.1, v9.2 or v9.3 with "1) Update" in the flash script (keeps your apps and data).

**Updates without a PC (Pipa Helper 3.7)**
- **Pipa Helper > System > Updates:** "Check for updates" shows a new version. "Install update" downloads it and
  installs it into the second system slot while you use the tablet. One restart at the end. Your apps and data stay.
- Updates are small: a delta of about 100 MB instead of the full ROM.
- If the new system does not start, the tablet goes back to the old one by itself.
- "Check automatically" (optional): once a day, a notification only. It downloads nothing.
- This works from v10 on. To get v10 from v9.3 or older, use the flash script (PC) one more time.

**Smoother screen**
- **Lock screen and unlock:** the lock screen now follows your refresh rate setting. Before, it always ran at 144 Hz
  and switched to 120 Hz in the middle of each unlock animation, which made the animation stutter.
  - Auto and High: 120 Hz on the lock screen, the home screen and in apps (as on the OPPO Pad Mini).
  - High > Refresh rate > **FPS Max 144 Hz**: 144 Hz everywhere. Games in OPPO's list can use up to 144 Hz.
- **Wake up:** one short stutter about half a second after each wake is gone (kernel walt-hi17: the panel's
  dimming command is sent in one transfer).
- **Games:** the main game thread runs on the fastest CPU core (BGMI, PUBG MOBILE and other heavy games: steadier
  frame rate). BGMI uses the same refresh rule as PUBG MOBILE.

**Pen (kernel walt-hi16+, Pipa Helper 3.0)**
- **Pen buttons in Notein and StarNote:** Pipa Helper > Pen > Pen buttons > "Apps made for the Xiaomi pen". In these
  apps a press near the screen works as on HyperOS (for example the Notein back button).

**Connectivity**
- **Hotspot:** 5 GHz band and Wi-Fi 6.
- **Dual Wi-Fi:** two Wi-Fi networks at the same time (as on HyperOS).
- **Quick Settings:** hotspot and Dolby Atmos tiles (Pipa Helper 3.1).

**Fixes for a warm tablet and a camera crash**
- **Face unlock with a second user, a guest or a private space:** the face service could not make its folder for
  that user and Android retried without end. The tablet stayed warm (about 1.5 CPU cores busy) and a face log
  filled the storage (up to 100+ GB). Fixed; the face log is also quiet now. The update cuts an oversized face log
  once.
- **Face unlock in a dark room** no longer crashes the camera service.
- Do not use the KernelSU module "pipa ColorOS 17 Thermal & Battery Fix" with v10: v10 has the face fix built in.
  Remove the module after the update. Its power settings are not needed: in our unplugged test its lower CPU floor saved
  about 1.5 % of screen-on idle power (259 vs 263 mA); the warm tablet came from the face loop.

**Settings and system**
- **Floating windows:** up to 4 at the same time (before: 2; OPPO's "panorama" multi-window mode allows only 2 on
  tablets with 8 GB RAM, the port turns it off). Recents: tap the app icon above a card for Floating window or
  Split View. v10.1: 4 (5 with a smaller Display size), with panorama on and the four-finger gestures (see above).
- **Battery > Battery health:** "Maximum capacity" is shown.
- **Extra dim** (Settings > Accessibility) works.
- **Google switch** (Settings > System & update > Google settings): Off turns off Google Play services (and with it
  Quick Share). On turns them on again. The system no longer asks you to turn Google on again and again.
- **Double tap to wake** can be turned off.
- **Charging limit:** the limit also holds while the screen is off. Before, the tablet could charge past it while it
  slept.
- **Collect logs** (Pipa Helper > System): includes the log of a spontaneous restart, and errors of the last hours in a
  file that stays after a restart (below 10 MB).

## Notes

- **The first boot takes about 1 minute longer** than usual: Android compiles the framework. Do not reboot it.
- Update from v9.x, v10, v10.1 or v10.2: flash with "keep data" (answer `1`). From another ROM: clean install (answer
  `2`, then type `ERASE`). A clean flash erases data.
- **The first minutes after a clean flash:** the port installs Play Store, Gboard, the Google app and the SukiSU Nova
  manager in the background (about 1 minute). Let it finish.
- **Time zone after a clean install:** the tablet starts on China time (UTC+8). The automatic time zone needs a
  SIM card, so set it once: Settings > search "Date & time" > turn off the automatic time zone > choose your region.
- **If the flash stops with "Failed to set slot B":** the bootloader sometimes reports no slots. Run
  `fastboot reboot bootloader`, then start the flash script again. Nothing was written at that point.
- **Technical:** ROM super.img md5 `7b78038cfd5741ecb2424e16761118b5` (pt180), boot image md5
  `239d02f4c95087086d7f8f9320e7b078` (walt-hi17).
  Source and step list: https://github.com/Stefan-Atanasov/pipa-cos17-port
- **KernelSU modules:** script modules (`service.sh`, `post-fs-data.sh`) and `system.prop` work. Modules that
  replace system files (a `system/` folder) need a KernelSU metamodule; none is included. Modules with their own
  SELinux rules (`sepolicy.rule`) are not tested. Zygisk modules need a Zygisk implementation.

## Known issues

- **Going back after v11 needs a clean install** (BUGS 249): v10.x cannot open the data after a v11 start (Mi logo for
  some minutes, then TWRP). Flash v11 again with "keep data" (the data is still there), or install v10.x clean.
- **OPPO firmware (system) updates** stay off: they are for the OPPO tablet. OPPO app updates work (Pipa Helper).
- **SOTA version row** in Settings appears after the first OPPO app update check that finds everything current, or
  after Install.
- **Animation style Rich** (Pipa Helper > Effects) drops about 4 times more frames than Smooth (the default) in fast
  app open/close: the GPU of the Snapdragon 870 is at its limit. Use Smooth for the smoothest result.
- **Apps with a root check** (for example some banking or streaming apps) can refuse to start: KernelSU is built
  into the kernel. A kernel without root is planned for a later release.
- **Excel and document viewer:** scrolling in the default document viewer (Excel files) feels jittery. The app is
  slow at 120 Hz; Settings and other apps are smooth.
- **RAM in heavy games:** in BGMI and Racing Master with less than 1 GB free, frames drop and sound can cut. Tested on
  8 GB only. **The 6 GB Pad 6 is not tested** (OPPO's rule gives it a 3072 MB lz4 zram).
- **Keyboard cover:** with the cover attached Android lists a touchpad and a mouse the cover does not have
  (cosmetic; a game may show a controller icon).
- **Bypass charging** in games: it starts only when Game Assistant > Bypass charging has "auto open" on (or you turn
  it on in the Game Assistant panel), and it turns off with the screen off. This is the same on stock ColorOS.
- **Smart charging:** the 80 % hold needs ColorOS's sleep prediction, which trains only after several nights without
  a reboot. The fixed charging limit works.
- **Navigation bar:** some apps draw content behind it.
- **HeyTap:** this CN ROM and global OPPO/OnePlus phones use separate account servers.
- **Play Integrity:** only BASIC integrity. No keybox is included.
- **Find My Device** (it cannot be switched on) and **cloud password sync** are not available.
- **USB-C monitor:** colours on the monitor are a bit warm.
- Public list: https://github.com/Stefan-Atanasov/pipa-cos17-port/blob/main/KNOWN-ISSUES.md

## Tests v11

- [x] Update as a v10.3 user: v10.3 (pt192, clean, 2026-12-03) -> v11 full payload through the Pipa Helper install path
      (pipa_port service, update_engine): installed, the new slot started, merge completed
- [x] Clean flash of the v11 PC package with `FlashLinux.sh` (`2`, `ERASE`): setup wizard, home gesture right after the
      setup (BUGS 248), device_check 57 pass / 0 fail / 2 warnings (pt203); pt204 = pt203 + b8 (security patch date),
      clean flash too
- [x] OPPO app updates: 12 OPPO apps installed from OPPO's server; "OPPO apps are up to date" list; SOTA version row in
      Settings > About device > Version
- [x] Floating window in Recents with "Fewer effects" shows as a card and opens as a floating window again (BUGS 246,
      user test)
- [x] Security patch: Settings shows November 1, 2026; v10.x (09) -> v11 (11) with a PIN: unlock OK; v11 -> older build
      with data kept: /data cannot be mounted (BUGS 249), v11 again: data OK

## Tests v10.3

- [x] device_check pt192 + walt-hi18 after the update: 58 pass, 0 fail, 1 warn (adaptive colour sensor value, as on v10.2)
- [x] Update as a v10.2 user: pt189 with Theme Store in /data/app (version 1711180), then the v10.3 update from v10.2
      through the Pipa Helper install path (pipa_port service, update_engine): installed in 4 min, the new slot started
      with kernel walt-hi18, merge completed; Theme Store is the patched system app (1711181), the /data copy is gone;
      0 crashes, 0 pipa_port denials
- [x] Theme Store with a Hong Kong account: the China catalogue loads (same patch as in this build)
- [x] Touchpad: the touchpad fix confirmed by a tester with the keyboard cover (walt-hi18); OPPO's touchpad page works
      with the touchpad (emulated touchpad on the maintainer tablet); Pipa Helper > Keyboard > Touchpad settings opens it
- [x] Pipa Helper 4.0: External display Extend / Mirror writes the setting (0 / 1); replug applies it (monitor test 2026-11-28)
- [x] DCS removed, ad services disabled once, Mi Canvas in the bundled apps (an installed Mi Canvas is kept), volume
      panel default right
- [x] Bluetooth headphones (Sennheiser MOMENTUM 4, YouTube): after a 40 s pause the sound is back 0.6 s after play

## Tests v10

- [x] device_check pt180 + walt-hi17: 58 pass, 0 fail, 1 warn (natural tone display off on a fresh setup)
- [x] Refresh: Auto and High 120 = 120 Hz on home, Settings, scroll, screen off and lock screen; FPS Max 144 = 144 Hz
      everywhere (OPPO's own peak, no correction by the port service)
- [x] Unlock trace: no refresh switch in the unlock animation; 0 frames over 25 ms
- [x] Wake trace (3 wakes): worst display commit 5.3-5.8 ms (walt-hi16: 20-27 ms), no DSI errors
- [x] Fast app open/close trace: Smooth 0.6 % dropped frames; Rich about 3 %
- [x] OTA: pt175 -> pt176 -> pt177 by Pipa Helper on the maintainer tablet; a tester on pt172; pt177 -> pt178 (the first v10
      upload) with update_engine on the maintainer tablet
- [x] Floating windows: 4 at the same time; split view, Recents and Pipa Helper in a floating window work
- [x] v10.1 (pt181): OTA from pt180 with update_engine (merge completed); 5 floating windows at a smaller Display size (4 at the default); four-finger pinch out
      3 floating -> 3-way split, 2 -> 2-way split, 1 -> full screen; pinch in back to floating windows; 0 crashes,
      0 low-memory kills with 5 windows (3.8 GB free); device check 57 pass, 0 fail
- [x] Back gesture: left edge, right edge, portrait and landscape
- [x] Clean flash with the v10 package of pt178 (= this build without step 9u): setup wizard, first-boot installs,
      root; then pt178 -> pt179 -> pt180 as OTA deltas on the same tablet
- [x] Second user (pm create-user + switch): 0 face errors, folder made, nothing after the user is removed
      (before: ~21000 errors and 7 MB of face log in 25 s)
- [x] 20 wakes in the dark with face unlock: 0 camera service crashes (before: 1 in 3-4 wakes)
