#!/bin/sh
# Flash one super.img to the tablet: super only, slot B, no firmware, no wipe.
#
#   sh flash_super.sh [-y] <name>     names below; or: sh flash_super.sh [-y] <path> <md5>
#   -y answers the confirmation prompt (needed when run without a terminal, e.g. via `!`)
#
# The tablet can be booted (ADB) or already in fastboot. The image md5 is checked first and the
# script stops on a mismatch. Rollback = the same script with "beta4".
set -eu
YES=0; [ "${1:-}" = -y ] && { YES=1; shift; }
P=${PIPA_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}   # the folder that holds COS17/
case ${1:?usage: flash_super.sh [-y] <name> (names: the case list below, e.g. beta6, beta4) or flash_super.sh [-y] <path> <md5>} in
    roundtrip)   IMG=$P/port-work/roundtrip/img/super.img;   MD5=090e5a32031d61824c213284530daa01 ;;
    beta4)       IMG="$P/COS17/ColorOS17 Port for pipa-beta4-20261017/super/super.img"; MD5=4ba0e1937fe207be497eb42eac04ba48 ;;
    beta5-2d)    IMG=$P/port-work/beta5-2d/img/super.img;    MD5=3dfbe1816afec27f519ee0fed5b86145 ;;
    beta5-2e)    IMG=$P/port-work/beta5-2e/img/super.img;    MD5=3340aae245fcc14143d6bea544ed5150 ;;
    beta5-2f)    IMG=$P/port-work/beta5-2f/img/super.img;    MD5=bcf016f7d68fb51851f95e5885d68076 ;;
    beta5-2g)    IMG=$P/port-work/beta5-2g/img/super.img;    MD5=79add8ff20ff98d62981f3247901bbc0 ;;
    beta5-2h)    IMG=$P/port-work/beta5-2h/img/super.img;    MD5=82c48b0496d9e1f1f7619b2c84462295 ;;
    beta5-2i)    IMG=$P/port-work/beta5-2i/img/super.img;    MD5=d9c5bb8adf7644dc45726e9fb7bbc546 ;;
    beta5-2j)    IMG=$P/port-work/beta5-2j/img/super.img;    MD5=f5c63fabc1bc224d34494c42680fe9fb ;;
    beta5-2k)    IMG=$P/port-work/beta5-2k/img/super.img;    MD5=c4d337575af8daa4f18621ce6e01ada7 ;;
    beta5-2l)    IMG=$P/port-work/beta5-2l/img/super.img;    MD5=b517e27b3445b9449f4d0fbb1d12449f ;;
    beta5-2m)    IMG=$P/port-work/beta5-2m/img/super.img;    MD5=989d94be82b18fb8db5aa41e6632f9f6 ;;
    beta5-2n)    IMG=$P/port-work/beta5-2n/img/super.img;    MD5=ece2e9e11c2506b86efde8e6fb28d8df ;;
    beta5-2o)    IMG=$P/port-work/beta5-2o/img/super.img;    MD5=8b0133e3426f45b707b31c98f1d6f29c ;;
    beta5-2p)    IMG=$P/port-work/beta5-2p/img/super.img;    MD5=8041c1563a559b88ec0e2cdd3d702996 ;;
    beta5-2q)    IMG=$P/port-work/beta5-2q/img/super.img;    MD5=9de195f15f9c28822f83dd23eaa88d54 ;;
    beta5-2r)    IMG=$P/port-work/beta5-2r/img/super.img;    MD5=6b102f06d38a50c8a90ae75555766a4b ;;
    beta5-2s)    IMG=$P/port-work/beta5-2s/img/super.img;    MD5=cf4e642ff938c97fb695f9b92b93af11 ;;
    beta5-2t)    IMG=$P/port-work/beta5-2t/img/super.img;    MD5=cfc39157a4e689da5ce62e9da0814642 ;;
    beta5-2u)    IMG=$P/port-work/beta5-2u/img/super.img;    MD5=e50a67c459da943d9c570d4f0a618706 ;;
    beta5-2v)    IMG=$P/port-work/beta5-2v/img/super.img;    MD5=4bd035e9d3ee1ad742796bf6420fda7b ;;
    beta5-2w)    IMG=$P/port-work/beta5-2w/img/super.img;    MD5=220a449b753e8051f2aa1abeea78a501 ;;
    beta5-2x)    IMG=$P/port-work/beta5-2x/img/super.img;    MD5=c0eaec48e68bc3c8bfc7d67138aacfb3 ;;
    beta5-2y)    IMG=$P/port-work/beta5-2y/img/super.img;    MD5=d14341692447a5934cd1ef7b432a13a7 ;;
    beta5-2z)    IMG=$P/port-work/beta5-2z/img/super.img;    MD5=10a96a0384ecd8945ff083305723fba3 ;;
    beta5-3a)    IMG=$P/port-work/beta5-3a/img/super.img;    MD5=fe3a01420b4e1c30a5372981c67b263d ;;
    beta5-3b)    IMG=$P/port-work/beta5-3b/img/super.img;    MD5=f85d4d5b1208c14719a0c70dbaea83e6 ;;
    beta5-3c)    IMG=$P/port-work/beta5-3c/img/super.img;    MD5=2a253f6501de7cef2be9c76ca7770654 ;;
    beta5-3d)    IMG=$P/port-work/beta5-3d/img/super.img;    MD5=2831f53923a046c428507b5f60b6102b ;;
    beta5-3e)    IMG=$P/port-work/beta5-3e/img/super.img;    MD5=2efdaae3aaf4480520e1eddfffafa479 ;;
    beta5-3f)    IMG=$P/port-work/beta5-3f/img/super.img;    MD5=88262647f430cef1a37a3f179e1d9826 ;;
    beta5-3g)    IMG=$P/port-work/beta5-3g/img/super.img;    MD5=3fe7303c70ea87d39a091b29204a7567 ;;
    beta5-3h)    IMG=$P/port-work/beta5-3h/img/super.img;    MD5=6842099375e52a27dfd135365f361df6 ;;
    beta5-3i)    IMG=$P/port-work/beta5-3i/img/super.img;    MD5=16cd33c2d9d17875141e13c9a925dbcc ;;
    beta5-3j)    IMG=$P/port-work/beta5-3j/img/super.img;    MD5=98820de3af5df2349d311505ba6e9c39 ;;
    port-pt3)    IMG=$P/port-work/pt3/img/super.img;         MD5=cd30ab3df125f3849e435de4b09a9e44 ;;   # port.sh (single tree) = 3j
    port-pt4)    IMG=$P/port-work/pt4/img/super.img;         MD5=b75a944c851144b14073f4085f35cb5e ;;   # pt3 + 3k (odm interconnect from C.06), TEST
    port-pt6)    IMG=$P/port-work/pt6/img/super.img;         MD5=3b76c9b6e9c78a98fb3148a2c561038c ;;   # pt3 + 3l (64-bit mediaserver), TEST
    port-pt7)    IMG=$P/port-work/pt7/img/super.img;         MD5=feeab1558be8de8a2fe8392bab2043fd ;;   # pt6 + 3m (media profiles path), TEST
    port-pt8)    IMG=$P/port-work/pt8/img/super.img;         MD5=b0b557e6ce56b11b439e73e696b7cd97 ;;   # pt7 + 3n (pen ready ~1 s after screen-on), TEST
    port-pt9)    IMG=$P/port-work/pt9/img/super.img;         MD5=99daa786ff18801e4b3a48b2d3b69f01 ;;   # pt8 + pipa_port map on apex_art_data_file (boot.oat), TEST
    port-pt10)   IMG=$P/port-work/pt10/img/super.img;        MD5=15281b87ea5d88c2452e291c6515d711 ;;   # pt9 + 3o per-app identity (Netflix Pixel 6, Google Photos Pixel XL), TEST
    port-pt11)   IMG=$P/port-work/pt11/img/super.img;        MD5=073694b0db32209dc040849d5f6ceb28 ;;   # pt10 + pipa_port boot.oat execute + statsdw dontaudit (3o side effect), TEST
    port-pt12)   IMG=$P/port-work/pt12/img/super.img;        MD5=7b3973dcde3e827ebba48079d71b9bc3 ;;   # pt11 + SukiSU manager v4.3.0 (41100) + upgrade logic, TEST
    port-pt13)   IMG=$P/port-work/pt13/img/super.img;        MD5=6b6a367b5d264e37950e32c309548304 ;;   # pt12 + 3p Google Photos NEXUS_PRELOAD feature, TEST
    port-pt14)   IMG=$P/port-work/pt14/img/super.img;        MD5=d0c2830e0c0d2b7ea79d02ef5eebada8 ;;   # pt13 + 3q HDR = Natural/P3 + EDR off, 3r Standard warm, pen capsule, Game Filter, nandswap sys_admin, TEST
    port-pt18)   IMG=$P/port-work/pt18/img/super.img;        MD5=496f03bc546fa09f0ef3b27e851b71c4 ;;   # pt14 + 3s adaptive tone (CCT stream, real lux, curves, bedtime, dark locks) + pipa_port loop ioctls, TEST
    beta6)       IMG=$P/port-work/beta6/img/super.img;       MD5=d79419f9cd8be13b9610ed95394da0e2 ;;   # pt18 content + 3t battery log + 3u pen dock + 3v fast service start + 3w face rules, RELEASE
    pt24)        IMG=$P/port-work/pt24/img/super.img;        MD5=2e0bb489e3b91e9055b257922d2012c5 ;;   # 4i-4l (screen attention, USB-C monitor, OShare, Quick Share), TEST
    pt26)        IMG=$P/port-work/pt26/img/super.img;        MD5=7242acc38c238f30b18767af7c59b044 ;;   # pt24 + 4m charge stop field, 4n QoS, 4o touch HAL, beta7-rc1
    pt27)        IMG=$P/port-work/pt27/img/super.img;        MD5=1494512b57d786ec4d368663fab28095 ;;   # pt26 + 4p bypass charging + service.sh process savings (cloud), TEST
    pt28)        IMG=$P/port-work/pt28/img/super.img;        MD5=473409600266101b73b83eb07c3cdbfb ;;   # pt27 content (+ usb/present fix) on donor C.07 (17.0.0.104), TEST
    pt29)        IMG=$P/port-work/pt29/img/super.img;        MD5=744c37c47733a9cf4cc553384d8b182e ;;   # pt28 + 4q VINTF removals + 4r HAL shim host (gameopt, panel, misc, touch), C.07, BOOTLOOP (two labels for gameopt), do not flash
    pt30)        IMG=$P/port-work/pt30/img/super.img;        MD5=675c329137a84db5b8ed58719dae33b6 ;;   # pt29 with the gameopt label fix (4r), C.07, TEST
    pt31)        IMG=$P/port-work/pt31/img/super.img;        MD5=7a3ba101b210fe469f0ef34b75a9f3ca ;;   # pt30 + charge cap (bypass, limit) + gameopt type 100 fix, C.07, TEST
    pt32)        IMG=$P/port-work/pt32/img/super.img;        MD5=db4cc06015ca68000589eb2e2b320c2b ;;   # pt31 + 4t Game Eye Care, C.07, TEST (beta7 candidate)
    pt33)        IMG=$P/port-work/pt33/img/super.img;        MD5=6051558be69b08890cb1216dc2dd776b ;;   # pt32 + 4u About banner (17.0) + 4v gesture bar 600 ms, C.07, TEST
    pt34)        IMG=$P/port-work/pt34/img/super.img;        MD5=ae8684ae3608440557c2001bfd179322 ;;   # pt33 + 4w bypass hysteresis (cap again at 20 %), C.07, TEST
    pt35)        IMG=$P/port-work/pt35/img/super.img;        MD5=1f69ceb319ebac5ab489c3722c4e060f ;;   # pt34 + 3o games as RedMagic Nova (BUGS 62), C.07, TEST
    pt36)        IMG=$P/port-work/pt36/img/super.img;        MD5=3fe1ecb2c5f9c28eca5d51d28013c2b0 ;;   # pt35 + 3o PUBG Nova + crDroid game devices (BUGS 62), C.07, TEST (beta7 candidate)
    pt37)        IMG=$P/port-work/pt37/img/super.img;        MD5=26fe62970cbe86701de1de880b4d6fe2 ;;   # pt36 + 4x no dedup scan / Turbo Pocket, C.07, TEST (beta7 candidate)
    pt39)        IMG=$P/port-work/pt39/img/super.img;        MD5=066d526c878d53079d2a2e7917bfce17 ;;   # pt38 + 4z boot image on /data (stale boot-framework removed), C.07, TEST
    pt40)        IMG=$P/port-work/pt40/img/super.img;        MD5=7449ec281f79fa3de6ec4dbd46d00892 ;;   # pt37 + 4y + 4z (no prebuilt boot image: odrefresh builds it on /data), C.07, TEST
    pt41)        IMG=$P/port-work/pt41/img/super.img;        MD5=59bc28c6a5c5db2ed09e3ccb62220504 ;;   # pt40 + 5a-5e (USB-C monitor 120 Hz, extended screen, float limit, PC Extend/Mirror odmf, monitor 200 dpi), C.07, TEST (beta7 candidate)
    pt42)        IMG=$P/port-work/pt42/img/super.img;        MD5=29bb1aa1b6ffb47be10611a4690bac1a ;;   # pt41 + 5f (SELinux rules from a full capture: UI First hints, f2fs GC nodes; Find My Device removed), C.07, TEST (beta7 candidate)
    pt43)        IMG=$P/port-work/pt43/img/super.img;        MD5=c6e79ee92e8deefe81cccc1f413dd470 ;;   # pt42 + 5f rules: ux_flag read, tcp sysctls, dontaudit vendor_init name props, C.07, TEST (beta7 candidate)
    pt44)        IMG=$P/port-work/pt44/img/super.img;        MD5=dab80f305af39e81ce7fa8f328728f56 ;;   # pt43 + 5g: launcher/SystemUI blur at tier 3 (app feature + debug.systemui.gaussblur_level=2), helper 0.9 two-state tile, TEST
    pt45)        IMG=$P/port-work/pt45/img/super.img;        MD5=c5e414ffe216431b18d6928d6c3cd030 ;;   # pt44 + 5h: SELinux clean-up (perf HAL ux_state, frame boost for more apps, dontaudit probes), TEST (beta7 candidate)
    pt46)        IMG=$P/port-work/pt46/img/super.img;        MD5=c1f54a2d0ab43b32624f5715815a1914 ;;   # pt45 + 5i: SELinux round 2 (UI First/frame boost hints, dontaudit probes) + Bedtime restore per key, TEST (beta7 candidate)
    pt47)        IMG=$P/port-work/pt47/img/super.img;        MD5=9bbfb1e5a850a868e18f277548f71011 ;;   # pt46 + 5j: SELinux round 3 (camera/media UX, dontaudit perf HAL scene writes, app probes), TEST (beta7 candidate)
    pt48)        IMG=$P/port-work/pt48/img/super.img;        MD5=5545aef33ca6b84a52bd379d9fe8404e ;;   # pt47 + 5k: last SELinux items (0 denials in normal + advanced capture), TEST (beta7 candidate)
    pt49)        IMG=$P/port-work/pt49/img/super.img;        MD5=c1dc3977c3853c5e4fca23e42b692595 ;;   # pt48 + 5l: Xiaomi game thermal profile while a game is in front (helper 1.0 GameKeeper, sconfig 20), TEST (beta7 candidate)
    pt50)        IMG=$P/port-work/pt50/img/super.img;        MD5=3075e8c9c4af377f929b42c545503b58 ;;   # pt49 + helper QUERY_ALL_PACKAGES (game detection works), beta7
    pt52)        IMG=$P/port-work/pt52/img/super.img;        MD5=c658bcb135eb57d866a9b7479905dbc9 ;;   # pt50 + 5m SukiSU manager r1 + 5n face worker guard, crashbox dontaudit (test; image deleted 2026-11-05)
    pt53)        IMG=$P/port-work/pt53/img/super.img;        MD5=baa21d5c0e6d80448c13f6a11cc7b85a ;;   # pt52 + 5o last SELinux noise (test; image deleted 2026-11-05)
    pt54)        IMG=$P/port-work/pt54/img/super.img;        MD5=2715d951f4a4a165153720fb6479308b ;;   # pt53 + 5p oiface/horae for SDK 34 games, gmscore frame boost (test; image deleted 2026-11-05)
    pt55)        IMG=$P/port-work/pt55/img/super.img;        MD5=95724aca3367900ab5c405e1136dfb5a ;;   # pt54 + 5q game service UI First ioctl (test; image deleted 2026-11-05)
    pt56)        IMG=$P/port-work/pt56/img/super.img;        MD5=46b49fb8d81a7c75e719afad447103e7 ;;   # pt55 + 5r OShare store guard = beta7 (release)
    pt56-madb)   IMG=$P/port-work/pt56-madb/img/super.img;   MD5=92f7336fcd93859226f9cea7e7cac07d ;;   # pt56 + 5s maintainer adb key (NEVER publish)
    pt57)        IMG=$P/port-work/pt57/img/super.img;        MD5=c343e0fbfaa77283c327d18ca0058f14 ;;   # pt56 with FindMyPhone kept (setup wizard needs its provider) = beta7 hotfix
    pt60)        IMG=$P/port-work/pt60/img/super.img;        MD5=91eee7199de0d6e1286fc5bde173edb1 ;;   # pt57 + 5t blur switches/defaults, SukiSU retry, helper 1.1 + 5u Play Store/Gboard/Google + pipa_port selinux_check_access
    pt61)        IMG=$P/port-work/pt61/img/super.img;        MD5=b0fd604aeec329ce610063b0e7930e28 ;;   # pt60 + 5u rules map/selinuxfs + dontaudit idmap2 (beta7.1 candidate)
    pt62)        IMG=$P/port-work/pt62/img/super.img;        MD5=659d16935bc215c5a6f913e2c43b0c39 ;;   # pt61 + once-switch Fast/blur/glow on every install (beta7.1 final candidate)
    pt63)        IMG=$P/port-work/pt63/img/super.img;        MD5=acd73e2e27e955b779d56e2db1af5d01 ;;   # pt62 + 5v Battery long-charge pop-up off (beta7.1 candidate)
    pt65)        IMG=$P/port-work/pt65/img/super.img;        MD5=5e7cd19d02d9e48f8262818d800d2710 ;;   # pt63 + 5w software AEC + AGC (beta7.2 candidate)
    pt66)        IMG=$P/port-work/pt66/img/super.img;        MD5=42408ca5adb950a7da8123b54dcbccbf ;;   # pt63 + 5w v2 (wrapper as audio.primary.pipaaec.so; pt65 boot-looped)
    pt67)        IMG=$P/port-work/pt67/img/super.img;        MD5=bc193a1ae9017b44fc72dba020a3d707 ;;   # pt66 + 5x (quiet logs, Logs tile, pipa power profile, UAH/QoS/prop spam)
    pt68)        IMG=$P/port-work/pt68/img/super.img;        MD5=58ffd621b7faf50fc3208632c52b7ae6 ;;   # pt67 + 5x tansSa2Event + 2 codec trace props
    pt69)        IMG=$P/port-work/pt69/img/super.img;        MD5=e7ff12e80f2a4f7a51d25020f4797c11 ;;   # pt68 + 5y stock HyperOS 2 Dolby decoders (OMX.dolby.*)
    pt70)        IMG=$P/port-work/pt70/img/super.img;        MD5=fbcbfcc5ee28e08a6d74a57b409933f1 ;;   # pt68 + 5y v2 Dolby decoders, OMX list via media_codecs_kona.xml
    pt71)        IMG=$P/port-work/pt71/img/super.img;        MD5=1f4b216fb0cda946d11a69a7a9fac4a8 ;;   # pt70 + 5y OMX HAL manifest + 5z stock libhwdap
    pt72)        IMG=$P/port-work/pt72/img/super.img;        MD5=9af9a67f36351e02ecec6fd96f55ff6e ;;   # pt71 + 5y libui_legacy shim for the Dolby OMX plugin
    pt73)        IMG=$P/port-work/pt73/img/super.img;        MD5=5259b0fcc1d4d3794feb1b275f8b6c53 ;;   # pt68 + 5z stock HyperOS 2 libhwdap
    pt74)        IMG=$P/port-work/pt74/img/super.img;        MD5=4759aa8f356a4ffb1dbd23c1efecdae6 ;;   # pt73 + 6a speaker EQ in Dolby tunings, priv_app reads Dolby control props, helper 1.3
    pt75)        IMG=$P/port-work/pt75/img/super.img;        MD5=502fc7d754d085dc62716a66d68058a5 ;;   # pt74 + helper 1.4 (stock effect per output device)
    pt76)        IMG=$P/port-work/pt76/img/super.img;        MD5=60bab61842ad06bbbc84ff9f58a77510 ;;   # pt75 + helper 1.5 (per-device effect in device-protected storage, no crash before unlock)
    pt77)        IMG=$P/port-work/pt77/img/super.img;        MD5=dc67209b34d4f95fcda82a9e1f021f75 ;;   # pt76 + 6b first try (hidden category: OPPO controls still shown)
    pt78)        IMG=$P/port-work/pt78/img/super.img;        MD5=48dcfe20646ea7cf49b66f1c2af87d5a ;;   # pt76 + 6b (sound effects page: MiSound only, English)
    pt79)        IMG=$P/port-work/pt79/img/super.img;        MD5=75facdaa7d4eaa155ea012b6e2e3950b ;;   # pt78 + helper 1.6 (user-choice-only effect memory, both effects switched)
    pt80)        IMG=$P/port-work/pt80/img/super.img;        MD5=af3ca1b75fdfa2edacf42578621cb534 ;;   # pt79 + 6a B1 (-1 dB at 7.1/9 kHz)
    pt81)        IMG=$P/port-work/pt81/img/super.img;        MD5=016374aaaa6148f7bb6a020aaea2314e ;;   # pt80 + Ultra touch -> touch game mode (node 26) + 6c no DSP voice wake-up
    pt82)        IMG=$P/port-work/pt82/img/super.img;        MD5=4c00385c61d27cb26cb64e14d8c856bd ;;   # pt81 + 6e BT audio sharing flag + 6f name Xiaomi Pad 6 + 6g display size steps (built offline 2026-11-10, NOT tested)
    pt83)        IMG=$P/port-work/pt83/img/super.img;        MD5=df3dae2841994c9aba43a394de2c9eed ;;   # pt82 + 6h Miracast HWC virtual display prop + 6i headset jack input overlay (built offline 2026-11-10, NOT tested)
    pt84)        IMG=$P/port-work/pt84/img/super.img;        MD5=ac815a46fc89752210f270191e1bfebe ;;   # pt83 + 6j Wi-Fi fw recovery ini + touch shim: IME no longer sets the edge filter (built offline 2026-11-11, NOT tested)
    pt85)        IMG=$P/port-work/pt85/img/super.img;        MD5=452838c2f3a4725228909472114cc5ba ;;   # pt84 + 6k keyboard cover fold (daemon flag /proc/nanokbd, fold_remove); needs kernel walt-r20 for the fold (built offline 2026-11-12, NOT tested)
    pt86)        IMG=$P/port-work/pt86/img/super.img;        MD5=677f52ba23b55ba8d0525c1edc84ba55 ;;   # pt85 + 6l keyboard polish: angle 45..185, Super key = all apps (oplus-services dex edit: boot check first), on-screen keyboard default (built offline 2026-11-12, NOT tested)
    pt87)        IMG=$P/port-work/pt87/img/super.img;        MD5=a0c7bd721fb22b20084db0e5015747fb ;;   # pt86 + 6m feature audit values M1-M6 + helper 1.7 (BUGS 102 Dolby boot re-check)
    pt88)        IMG=$P/port-work/pt88/img/super.img;        MD5=505fbfaccba85698a8bd099c90433923 ;;   # pt87 + 6n hide corner-swipe assistant switch (BUGS 98) + 6o Never screen timeout
    pt89)        IMG=$P/port-work/pt89/img/super.img;        MD5=8d603546d26a05c51d9502aebd6e5a2c ;;   # pt88 + 6p launcher margins (BUGS 94) + 6q hide OTG switch (BUGS 100)
    pt90)        IMG=$P/port-work/pt90/img/super.img;        MD5=71c0b8c966030cb2bae805b443daf239 ;;   # pt89 + helper 1.8 (BUGS 108 MiSound cold-start default)
    pt91)        IMG=$P/port-work/pt91/img/super.img;        MD5=63f5917f461bbfc5dc07f796a7b22abb ;;   # pt90 + package cache key layer+ro.pipa.port.apps (BUGS-TODO 14)
    pt92)        IMG=$P/port-work/pt92/img/super.img;        MD5=ce5c18d7db359836f8da51d2b5296a7b ;;   # pt91 + 6r stock refresh + 144 column + dark-mode idle (BUGS 110/109/36)
    pt93)        IMG=$P/port-work/pt93/img/super.img;        MD5=10473f0a162712505b8ed91a84f8630e ;;   # pt92 + 6s ColorOS HWUI split (BUGS 109)
    pt94)        IMG=$P/port-work/pt94/img/super.img;        MD5=f3c4ef1bd039f7e0c5b267adce485f1b ;;   # pt93 + 6t stock OPPO memory setup (BUGS 89/99)
    pt95)        IMG=$P/port-work/pt95/img/super.img;        MD5=4521644ae861dc9ad6b64b2b707241c5 ;;   # pt94 + 6u 3 kswapd threads, pen input only while BT-connected (BUGS 111)
    pt98)        IMG=$P/port-work/pt98/img/super.img;        MD5=64041b8ae74adddadff1c063653f3799 ;;   # pt97 + 6x perf HAL owns the UI First scene (A/B), nandswap loop scheduler
    pt99)        IMG=$P/port-work/pt99/img/super.img;        MD5=90cc65f227eee0f1f0e819329013351a ;;   # pt97 + 6y SF early offsets = HyperOS vendor (BUGS 115, 144 Hz media-pill judder)
    pt100)       IMG=$P/port-work/pt100/img/super.img;       MD5=e53b15cd4a6da014d5685d123e0c403d ;;   # pt99 + 6z SF -6.5 ms late+early (no switch; BUGS 115)
    pt101)       IMG=$P/port-work/pt101/img/super.img;       MD5=0b33e61d65a4b03b82a5b0aa0d85a3fa ;;   # pt97 + 7a swappiness 100 vm+swapd (> 6 GB; BUGS 118)
    pt102)       IMG=$P/port-work/pt102/img/super.img;       MD5=7215a9755d76084fc3e31084227bf868 ;;   # pt101 + 7b /proc/touchpanel for oiface (kernel hi2; BUGS 117)
    pt103)       IMG=$P/port-work/pt103/img/super.img;       MD5=3156d1f448175736f02d2ad3fe79ba53 ;;   # pt101 + 7c Game Space 10.44.6 (7b parked)
    pt105)       IMG=$P/port-work/pt105/img/super.img;       MD5=5c979fc90398d260c21fe768bbb91c45 ;;   # pt103 + 7e perf HAL scene engine (stock UI First)
    pt106)       IMG=$P/port-work/pt106/img/super.img;       MD5=8f850443ac8b28c691887852a7bd931e ;;   # pt105 + 7g density 410 + 7h PixelOS grallocutils (RAW10)
    pt107)       IMG=$P/port-work/pt107/img/super.img;       MD5=6172343864129fa7ced6c1fac7c8a83a ;;   # pt106 + 7i location provider pin (com.oplus.location)
    pt108)       IMG=$P/port-work/pt108/img/super.img;       MD5=00135075f14b596d4b3e5140d0b326f6 ;;   # pt107 + 7j installer: skip appdetail, no virus-scan block (BUGS 126)
    pt109)       IMG=$P/port-work/pt109/img/super.img;       MD5=5dacd8bc8b0444181df78f4805ff17f3 ;;   # pt108 without 7g (density back to stock 370, BUGS 125)
    pt110)       IMG=$P/port-work/pt110/img/super.img;       MD5=251319c7e725f63dacd77c0ff6306ad9 ;;   # pt109 + service.sh: no SF scene pin when gpu_comp_static=1 (plan item 3)
    pt111)       IMG=$P/port-work/pt111/img/super.img;       MD5=fa8872436ebafd97b3a2a22b394ea5bb ;;   # pt110 + 7k launcher land grid (BUGS 125) + 7l update guard (BUGS 127)
    pt112)       IMG=$P/port-work/pt112/img/super.img;       MD5=40c1471f2af56d76f2d52f7b34281fb7 ;;   # pt111 + SOTA kept (com.oplus.sau + sauhelper; OTA still removed; BUGS 127 test)
    pt113)       IMG=$P/port-work/pt113/img/super.img;       MD5=cad7ccb49f9273f056d8797ff38e8d5a ;;   # pt112 + 7m Display size Large (BUGS 93)
    pt114)       IMG=$P/port-work/pt114/img/super.img;       MD5=ec0d989292aa5dc805a100e477a19ef9 ;;   # pt113 + Battery guard, 7l loud, Display size index sync (review 2026-11-17)
    pt115)       IMG=$P/port-work/pt115/img/super.img;       MD5=6a297e67f328cbf50f8d258262e3b6df ;;   # pt114 + camguard v2: face dark-room flush deadlock (BUGS 130)
    pt116)       IMG=$P/port-work/pt116/img/super.img;       MD5=e5db127a2afd8c493d39e6e8010414e6 ;;   # pt115 + 7n cota sepolicy (donor vendor rules, BUGS 127)
    pt117)       IMG=$P/port-work/pt117/img/super.img;       MD5=4c93f86715416a1323363c0c3e4cae8d ;;   # pt116 + 7o Live Clock styles _sw600dp (BUGS 107)
    pt118)       IMG=$P/port-work/pt118/img/super.img;       MD5=0b93c8c487d705bf9ae00444c9dc3119 ;;   # pt117 + 7p one-shot clock at tier 3 + helper 1.9 (no Animations tile)
    pt119)       IMG=$P/port-work/pt119/img/super.img;       MD5=fb6bae903c07ac99aa4773d0a106c13b ;;   # pt118 + 7k overlay v2 landscape grid (island overlap)
    pt120)       IMG=$P/port-work/pt120/img/super.img;       MD5=0ea67e8a50c92472095bfff4a8d52242 ;;   # pt119 + 7p launcher one-shot tier-2 spring timing
    pt121)       IMG=$P/port-work/pt121/img/super.img;       MD5=38c910edfe1ca91e9b4c5b4c2c49c9a5 ;;   # pt120 + 7p clock plugin flight + 7q tier 3 first boot + 7r facehal HAT skew
    pt122)       IMG=$P/port-work/pt122/img/super.img;       MD5=f189f62dd4d6207b560430e0bf61eecd ;;   # pt121 + helper 2.0 assistant service + 7s corner swipe (6n off)
    pt123)       IMG=$P/port-work/pt123/img/super.img;       MD5=0dce30c09dd89e0fec7f8552cbe15a58 ;;   # pt122 + Gemini app bundled (5u)
    pt124)       IMG=$P/port-work/pt124/img/super.img;       MD5=dc392467595624794fedc32e2cce7d72 ;;   # pt123 + 7t debug.sf.enable_hwc_vds=1 (Miracast picture, BUGS 80)
    pt125)       IMG=$P/port-work/pt125/img/super.img;       MD5=33cb3d07b5029f90d4cce1ee2eac6c81 ;;   # pt124 + 7u SukiSU Nova manager (needs kernel walt-hi9)
    pt127)       IMG=$P/port-work/pt127/img/super.img;       MD5=c3b0e2ef5f6d887fdf918c9d718e0a42 ;;   # pt125 + 7v Gboard after setup + 7w helper 2.1 (MiSound flag, Dolby page)
    pt149) IMG=$P/port-work/pt149/img/super.img; MD5=acef0dfe170696832c8728344651fdce ;; # v9.2 final: pt148 + 8s helper 2.8 (no Live blur QS tile, animation style waits for Apply)
    pt150-noenc) IMG=/mnt/reference/pipa/port-work/pt150-noenc/img/super.img; MD5=e225756da0bd1bab95c8bc609841d890 ;; # v9.2-noenc: pt150 + 3x (/data not encrypted; clean flash only, cannot be dirty-flashed over an encrypted /data)
    pt150) IMG=/mnt/reference/pipa/port-work/pt150/img/super.img; MD5=005ee0e577d7228043b20e9902d97ab8 ;; # v9.2 FINAL: pt149 + helper 2.8 Rich/Smooth only, reboot note, Reset waits for Apply
    pt151) IMG=$P/port-work/pt151/img/super.img; MD5=83d2a2c60e473c0e66a0411092613346 ;; # v9.3: 8t 32-bit Adreno set (BUGS 168), 8u helper 2.9 pen long press 500 + pen test reset (BUGS 167/169)
    pt152) IMG=/mnt/reference/pipa/port-work/pt152/img/super.img; MD5=0a76c4759a6fb68a6803c5a7b5ff915d ;; # test: pt151 + 8v pen near mode/dt2w/helper 3.0 (BUGS 170/174), 8w libgsl (185), 8x battery health (176)
    pt153) IMG=/mnt/reference/pipa/port-work/pt153/img/super.img; MD5=dd7b417df6df0cbaafed9bfd2cc28cb3 ;; # test: pt152 + rebuilt halshims touch (BUGS 174), 8y hotspot 5 GHz (171), 8z helper 3.1 Dolby/Hotspot tiles (172), 9a dual Wi-Fi (173)
    pt154) IMG=$P/port-work/pt154/img/super.img; MD5=b8e87c6146e75ad9ce0c36d9e8d6c310 ;; # test: pt153 + 9b pstore in Collect logs (BUGS 183), helper 3.1.1 Dolby tile off = previous effect
    pt155) IMG=/mnt/reference/pipa/port-work/pt155/img/super.img; MD5=792db6c54637cbe50c8a536c26de0013 ;; # test: pt154 + helper 3.2 Extra dim tile (BUGS 190)
    pt156) IMG=/mnt/reference/pipa/port-work/pt156/img/super.img; MD5=2448d2784c2d04b72d4276c4ffeee6fe ;; # test: pt155 + helper 3.3 update check (BUGS 191)
    pt157) IMG=/mnt/reference/pipa/port-work/pt157/img/super.img; MD5=aed5919021fc46c802c7013499901b18 ;; # test: pt156 + 9c own OTA cert (BUGS 193)
    pt160) IMG=/mnt/reference/pipa/port-work/pt160/img/super.img; MD5=d99089d91b7f222b46c2d85344abb624 ;; # test: pt159 + service OTA fixes (payload split, slot check after restart); use with boot-walt-hi16-su.img
    pt161) IMG=/mnt/reference/pipa/port-work/pt161/img/super.img; MD5=46f07f4a04c086edac36a8a7143cbc86 ;; # test: pt160 + OTA dual-boot guard (boot read rules); use with boot-walt-hi16-su.img
    pt163) IMG=/mnt/reference/pipa/port-work/pt163/img/super.img; MD5=909e563848ad2a701532247369b87a1f ;; # test: pt161 + 9f gameopt bind main thread to prime (BUGS 175); use with boot-walt-hi16-su.img
    pt164) IMG=/mnt/reference/pipa/port-work/pt164/img/super.img; MD5=80215eb5f0a9311fdad36648d26959e5 ;; # test: pt163 + 9g screen resolution switch (High/Low x0.8, SF low-res option); use with boot-walt-hi16-su.img
    pt165) IMG=$P/port-work/pt165/img/super.img; MD5=c58a4cfb5eb5b05a8054fd2b7c076717 ;; # test: pt164 + 9g without SF trigger + helper 3.5 (Screen resolution); use with boot-walt-hi16-su.img
    pt166) IMG=$P/port-work/pt166/img/super.img; MD5=a9b94642a20437bf3d59bd622b1549b6 ;; # test: pt165 + 9h OTA mirrors + delta (helper 3.6); use with boot-walt-hi16-su.img
    pt167) IMG=$P/port-work/pt167/img/super.img; MD5=67edcbb2dff65f9761bde88624d3ad9f ;; # release candidate: pt166 + OTA failure texts, helper double-tap guard; use with boot-walt-hi16-su.img
    pt168) IMG=$P/port-work/pt168/img/super.img; MD5=a512cc63ba1ea0992845e7b52589eebe ;; # v10 candidate: pt167 + 9i Google switch (BUGS 200) + 9j 4 floating windows (BUGS 201), helper 3.7; use with boot-walt-hi16-su.img
    pt169) IMG=$P/port-work/pt169/img/super.img; MD5=c295f163560c2abaed8aa7a7629b0b71 ;; # v10 candidate: pt168 + 9l BGMI refresh, 9m persistent error log, 9n back gesture at Low resolution; use with boot-walt-hi16-su.img
    pt170) IMG=$P/port-work/pt170/img/super.img; MD5=87a10c01868e34bc4948deac380ef1bf ;; # tester build: pt169 + pipa_port sys_nice (9m logcat priority); use with boot-walt-hi16-su.img
    pt176) IMG=$P/port-work/pt176/img/super.img; MD5=81d2415fa73cd1c375e077d664f97b00 ;; # tester build: pt175 + 9r peak 120 also in the 120 mode (BUGS 212); use with boot-walt-hi16-su.img
    pt177) IMG=$P/port-work/pt177/img/super.img; MD5=0f65b2e533a3183296b9c430b43f26d6 ;; # tester build: 9s lock screen refresh follows the mode, 9r defaultMaxRate 144, peak_check removed (BUGS 210/212); use with boot-walt-hi16-su.img
    pt178) IMG=$P/port-work/pt178/img/super.img; MD5=2d14aa43d52701b7394cb48268ae0afe ;; # 9t: no panorama workstation (4 floating windows); v10 ROM
    pt179) IMG=$P/port-work/pt179/img/super.img; MD5=3cdfab131f5c187df00c19ca8edbcfd7 ;; # 9u: face folder for each user, facehal verbose off, camera 3 guard (BUGS 214, 215)
    pt180) IMG=$P/port-work/pt180/img/super.img; MD5=7b78038cfd5741ecb2424e16761118b5 ;; # = pt179, 9u face folder code for user 0 only (no vendor_de listing denial); v10 ROM
    pt181) IMG=$P/port-work/pt181/img/super.img; MD5=0a2cbe4e2fd36b20ca5e8d0c0742a0ce ;; # = pt180, 9t out, 9v tablet panorama (RAM threshold 6 GiB: 5 floating windows + four-finger gestures); v10.1
    pt183) IMG=$P/port-work/pt183/img/super.img; MD5=cf9b5784863495a6aa6fb24837189ac3 ;; # = pt181 + 9w (launcher/SystemUI panorama RAM test, BUGS 217), helper 3.8 (BUGS 218/219), 4u tap -> update check; v10.1 replacement
    pt184) IMG=$P/port-work/pt184/img/super.img; MD5=9c77e2c4eb8bd31d48d73bdfcc00435c ;; # = pt183 + 9x (BUGS 220 SAU check: service.sh + sepolicy), helper 3.9; tablet-only test (v10.2 queue)
    pt185) IMG=$P/port-work/pt185/img/super.img; MD5=944024e574e0a0c56f321545b0d87c41 ;; # = pt184 + helper 3.9 root-module advice in the OTA restart dialog (BUGS 221); tablet-only test (v10.2 queue)
    pt186) IMG=$P/port-work/pt186/img/super.img; MD5=c560919cc0b680f95da3dd66e5ba0041 ;; # = pt185 + helper 3.9 SAU row: skip packages that are not installed, text "in the background"; tablet-only test
    pt187) IMG=$P/port-work/pt187/img/super.img; MD5=3b81fd119f6a44863aace0144b528219 ;; # = pt186 + 9y Theme Store + Music (del-app), SAU pkg:version filter (helper without OTA notifications); not flashed
    pt188) IMG=$P/port-work/pt188/img/super.img; MD5=cbbad1034e565771ac989172be4b24fa ;; # = pt187 + helper 3.9 OTA install notifications (OtaKeeper), update notification opens Updates, SAU offline check; BAD: helper crash loop before first unlock (fixed in pt189)
    pt189) IMG=$P/port-work/pt189/img/super.img; MD5=c5e30006a6e9a118ed4776dc9dd2ff06 ;; # = pt188 with the helper crash fixed (OtaKeeper device-protected prefs, try/catch, error fallback text); tablet-only test, v10.2 queue
    pt190) IMG=$P/port-work/pt190/img/super.img; MD5=7cf14c328dad4eab765f9cc999345653 ;; # = pt189 + 9z Theme Store region (BUGS 232), a1 no DCS + ad services off, a2 Mi Canvas first boot (BUGS 236), a3 volume right (BUGS 237), a4 helper 4.0 (BUGS 231 external display); replaced by pt191
    pt191) IMG=$P/port-work/pt191/img/super.img; MD5=e3d0ef211401f9261e5f8f30dfe2b2a6 ;; # = pt190, 9z Theme Store versionCode 1711181 (replaces the v10.2 /data copy); replaced by pt192
    pt192) IMG=$P/port-work/pt192/img/super.img; MD5=0809f4f4cc17a8cad969de469ef07706 ;; # = pt191 + helper 4.0 Keyboard > Touchpad settings (OPPO TrackpadActivity, safe.SETTINGS privapp); v10.3 with walt-hi18
    pt194) IMG=$P/port-work/pt194/img/super.img; MD5=0ffa2d7f839f60d960a53d08d00ae302 ;; # (image deleted 2026-12-02, test build) = pt192 + v10.4: a5/a9 root modules paused over the OTA merge (BUGS 221), 9z SIM country (232), a6 Theme Store install-existing (242), a7 16M main log, a8 helper 4.1 (Updates flow 243, custom identity 240)
    pt195) IMG=$P/port-work/pt195/img/super.img; MD5=a4811672a5250cefa0daf5ff58b3bd47 ;; # = pt194 + helper 4.1.1 (labels in the custom identity dialog); v10.4 candidate
    pt196) IMG=$P/port-work/pt196/img/super.img; MD5=b0639f3ada010c585d39dea18d371c13 ;; # first C.09 build (17.0.1.201 donor) = pt195 steps + b1 (BUGS 244) + Games 11.0.4; test build
    pt197) IMG=$P/port-work/pt197/img/super.img; MD5=6043872aaef5b91b5aa7b1af7114d978 ;; # = pt196 + b2 (C.09 boot noise: kmsg_wb_helper rc, ueventd RUS path); v11 candidate
    pt198) IMG=$P/port-work/pt198/img/super.img; MD5=d19a5f0a7c2297e3891ef43e8ea85c27 ;; # = pt197 + b3 (launcher Recents engine at anim level 3, BUGS 246); v11 candidate
    pt199) IMG=$P/port-work/pt199/img/super.img; MD5=6fa9761db8223ce4d062cedc291033f7 ;; # = pt198 + helper 4.2 (SOTA app updates, 3-row Updates card, Changelog) + b4 (INSTALL_PACKAGES)
    pt200) IMG=$P/port-work/pt200/img/super.img; MD5=d5786d204d2547db7bd4fd526627cc6a ;; # = pt199 + b5 (SOTA version row) + b6 (OPPO hotfix 17.0.1.201Patch01 launcher, repatched) + helper 4.2 final (System page order, up-to-date popup)
    pt201) IMG=$P/port-work/pt201/img/super.img; MD5=6614e85019bf1d358be19992a9c08c9f ;; # = pt200 + b5 fix (mksh: quoted | in ${v#*"|"}: SOTA version row)
    pt202) IMG=$P/port-work/pt202/img/super.img; MD5=26c77e4ac09a5f28737b85a9d748bdda ;; # = pt201 + helper release name "v11 (ptNNN)"; v11 release candidate
    pt203) IMG=$P/port-work/pt203/img/super.img; MD5=9c83e8286ef6fcc2f53264289cb51888 ;; # = pt202 + b7 (my_product anim_level 3: home gesture after a clean install, BUGS 248); v11 release candidate
    pt204) IMG=$P/port-work/pt204/img/super.img; MD5=db8edf886535f8909c5ec642470f74c1 ;; # = pt203 + b8 (security_patch = donor 2026-11-01)
    pt205) IMG=$P/port-work/pt205/img/super.img; MD5=32c7ce64b6de486c38efa31ebab46cae ;; # = pt204 + b9 (BUGS 254: helper job time limits, logs 26 s, helper 4.3 Reset); test build
    pt206) IMG=$P/port-work/pt206/img/super.img; MD5=b606da1c8e83648433c98650e74a71e0 ;; # = pt205 + c1 (BUGS 251: oplus_vrr ignore_emitevent false, browser video at full fps); test build
    pt207) IMG=$P/port-work/pt207/img/super.img; MD5=ec240395a2d14f22a76963f7d89c57e4 ;; # = pt206 + c2 (BUGS 258: SF offsets -2.5 ms everywhere; BUGS 257: cpuctl extension); test build
    pt208) IMG=$P/port-work/pt208/img/super.img; MD5=2fa3b5f21c3be3c6398bb5c22e1359d1 ;; # = pt207 + c3 (BUGS 259: OTI content_gap_ms 800 -> 2000); test build
    pt209) IMG=$P/port-work/pt209/img/super.img; MD5=5f8c06a0c52e70acc98dbebdb253f068 ;; # = pt208 + c4 (BUGS 263: perf HAL as stock: perfd dir, PM QoS owner root, LM AdaptLaunch/AppClassifier, UFS [11,4] off); test build
    pt210) IMG=$P/port-work/pt210/img/super.img; MD5=7e20a8b396c738b76233fcf615d60b38 ;; # = pt209 + c5 (BUGS 262: perfboostsconfig hint 0x109E -> libdolphin on); test build
    pt211) IMG=$P/port-work/pt211/img/super.img; MD5=58ebf6de214a824ce2ab073038869d76 ;; # = pt210 + c6 (BUGS 265: oplus.debug.sf.latch_unsignaled=0, no SF sync waits on unfinished app frames); test build
    pt225) IMG=$P/port-work/pt225/img/super.img; MD5=9b0d4f6dfce8342e693a104450cb4ef0 ;; # v12.1 candidate = v12 pt220 + db-dg (Low 80 %, high performance mode, launcher icon close fix, helper 4.5 Install from file, SukiSU Ultra cleanup)
    pt226) IMG=$P/port-work/pt226/img/super.img; MD5=2560cf2d8a2f136d7d0e54ce46242ec9 ;; # pt225 + dh (BT call echo)
    pt227) IMG=$P/port-work/pt227/img/super.img; MD5=4a0c3da1b86354424eeb994cfdec9723 ;; # v12.1 (OTA only) = pt226 + dj (Game Turbo density at Low); kernel walt-hi20a
    pt228) IMG=$P/port-work/pt228/img/super.img; MD5=64e9e64e4c7195357e97511b79181579 ;; # v12.1 corrected = pt227 + helper 4.6 (no resolution row, BUGS 297) + service.sh density repair
    pt230) IMG=$P/port-work/pt230/img/super.img; MD5=a663233e61dd99b6f9e7d3649ccbecbd ;; # v12.2 (OTA only) = pt228 + dk (screen attention, BUGS 298) + GamePerf/hp.sh (BUGS 300); kernel walt-hi20b
    pt231) IMG=$P/port-work/pt231/img/super.img; MD5=184af752f01ca592f5b45d0e31695842 ;; # test build = pt230 + dl (BUGS 320 PD charge limit) + service.sh comment trim + helper 4.7 (BUGS 303) + BUGS 306/307/309/304 source fixes
    pt232) IMG=$P/port-work/pt232/img/super.img; MD5=9223f1306239d53bf294e34d8be0f7c1 ;; # test build = pt231 + dm (BUGS 304 stadium corners) + helper 4.8 (BUGS 317 battery report, BUGS 318 release display, BUGS 237 volume bar side)
    pt233) IMG=$P/port-work/pt233/img/super.img; MD5=84bf773b44bc2ff42c65fe9f848daff3 ;; # v12.3 (PIPA_RELEASE=v12.3) = pt232 + helper 4.8 Chinese UI + 3x2 reorganized layout (BUGS 302)
    pt234) IMG=$P/port-work/pt234/img/super.img; MD5=69f771e2cfece4746f329c1424492d66 ;; # v12.3 (PIPA_RELEASE=v12.3) = pt233 + dn (BUGS 322 continuous auto-brightness lux stream + screen-off unregister)
    pt235) IMG=$P/port-work/pt235/img/super.img; MD5=53535cb69063e9030f2a550645c31014 ;; # test build (step do) = pt234 + BUGS 317 battery_report/collect_logs SELinux+ABX fix + BUGS 184 log_check + Helper 4.9 Russian UI
    pt236) IMG=$P/port-work/pt236/img/super.img; MD5=5c22a17e9a3c47b8860b75f92cfde324 ;; # v12.4 (steps do + dp) = pt235 + dumpsys fifo_file/dmesg ioctl SELinux + dp (BUGS 205 bootanim projection hold)
    pt237) IMG=$P/port-work/pt237/img/super.img; MD5=3862ea5f7f04ac05df13d33e856a07c0 ;; # v12.4 (steps do + dp + dq) = pt236 + dq (BUGS 305 60 Hz screen recording default + Helper 4.9 refresh rate toggle)
    pt238) IMG=$P/port-work/pt238/img/super.img; MD5=f4579a0101774f2f5d87c54f247919f0 ;; # v12.4 (steps do + dp + dq) = pt237 + dp OtaBootAnimGate 60 s OTA-tail projection hold (BUGS 205)
    pt239) IMG=$P/port-work/pt239/img/super.img; MD5=856324e26e73b01fdef36fc139594f80 ;; # test build = pt238 + dr (BUGS 324 DPI follows the forced size at Screen resolution Standard)
    pt240) IMG=$P/port-work/pt240/img/super.img; MD5=d57613a75eb0f62fb95a23d8d1beaffa ;; # v12.5 (PIPA_RELEASE=v12.5) = pt239 (pt238 + dr, BUGS 324)
    pt241) IMG=$P/port-work/pt241/img/super.img; MD5=ac7b0bd5744dbd6ebb4b49c70fc48477 ;; # test build = pt240 + ds (status bar 32dp, BUGS 325)
    pt242) IMG=$P/port-work/pt242/img/super.img; MD5=d237edcd56db3619540435a30864584d ;; # v13 (PIPA_RELEASE=v13) = pt241 (pt240 + ds, BUGS 325); PC package v13
    pt175) IMG=$P/port-work/pt175/img/super.img; MD5=5ffafe3447a04b978b2ac0682f650544 ;; # tester build: pt174 + 9r Auto refresh 120 like the Pad Mini (config + peak_check); use with boot-walt-hi16-su.img
    pt174) IMG=$P/port-work/pt174/img/super.img; MD5=f58b3381ef302333cc1c8c885183eaa2 ;; # tester build: pt173 + 9q clears OPPO density leftovers of Low, 9n/9p to drafts (like v9.3); use with boot-walt-hi16-su.img
    pt173) IMG=$P/port-work/pt173/img/super.img; MD5=509e51e18dcf95b39d81e6c8e8f65ce0 ;; # tester build: pt172 - 9g Low resolution (9q: back to High once) + err.log filter; use with boot-walt-hi16-su.img
    pt172) IMG=$P/port-work/pt172/img/super.img; MD5=5638087108143febed3e2beda9be819b ;; # tester build: pt171 + 9o block_suspend rule + 9p Smart Sidebar density at Low; use with boot-walt-hi16-su.img
    pt171) IMG=$P/port-work/pt171/img/super.img; MD5=d1464e923c6399ea9170120112cede19 ;; # tester build: pt170 + 9o charge-limit wake lock; use with boot-walt-hi16-su.img
    pt148) IMG=$P/port-work/pt148/img/super.img; MD5=05601378238518e677771d81048668bc ;; # v9.2 candidate: pt147 + 8r smooth refresh (animatingDelayTime 300, Auto 120 in apps, idle timeout 3500)
    pt147) IMG=$P/port-work/pt147/img/super.img; MD5=e43ae6bafd98a34f0af7741c4c8f11e4 ;; # v9.2 candidate: pt146 + pipa_logs label via file_contexts/init, meminfo rule, B1 rate limit by wall clock
    pt146) IMG=$P/port-work/pt146/img/super.img; MD5=b8a2857122839fb9861f0e41fa6d890e ;; # v9.2 candidate: pt144 + 8q helper 2.7 Collect logs / Wi-Fi notice / Games fix, full colour restore
    pt144) IMG=$P/port-work/pt144/img/super.img; MD5=8b6f89e452ceb54c38b39e2de5a555c4 ;; # pt143 - 8c + 8p B1 Wi-Fi capture + 110 cleanup (face supervisor, restore off) + review fixes, helper 2.6b
    pt143) IMG=$P/port-work/pt143/img/super.img; MD5=b22d12053f770982017c2a6ce8929031 ;; # pt142 + 8n helper 2.6 Optimise apps + 8o MSP 2.3.0 (BUGS 160 account login)
    pt142) IMG=$P/port-work/pt142/img/super.img; MD5=3d773d17c7298caac9a6bbd6d783a360 ;; # pt141 + 8m SAU app updates (BUGS 160/161: verity gate only for app updates, productName OPD2515)
    pt140) IMG=$P/port-work/pt140/img/super.img; MD5=411c2390f74965c3885ece004a568fd3 ;; # pt139 + 8l GCam AGC 8.8.224 V12.0 removable preload
    pt139) IMG=$P/port-work/pt139/img/super.img; MD5=1c0cd3f7815ea986d943bb8ea9b078c5 ;; # pt138 + 8k in product build.prop (vendor_init could not set vendor_audio_prop)
    pt138) IMG=$P/port-work/pt138/img/super.img; MD5=3ef53c1a590ba2a3f61379b64de46214 ;; # pt137 + 8j services.jar (BUGS 157 back focus, 158 Miracast temporary groups) + 8k vendor.audio.c2.preferred (BUGS 159 MediaRecorder audio)
    pt137) IMG=$P/port-work/pt137/img/super.img; MD5=be0d28e0ff10fe8e49abea94370ebe67 ;; # pt136 + 8i Qualcomm SF extension (Miracast HWC only for WFD, Gemini screen share BUGS 156), Super key path fix, keyboard page cleanup
    pt136) IMG=$P/port-work/pt136/img/super.img; MD5=7858a38369cdb9885bc0ade9eba304ee ;; # pt135 + 8h Pipa Helper round 2 (effects, games, Super key BUGS 155)
    pt135) IMG=$P/port-work/pt135/img/super.img; MD5=686aa42601781a79a79eb400951f9d36 ;; # pt134 + 8g device identity per game, Pipa Helper Games page (BUGS 150)
    pt134) IMG=$P/port-work/pt134/img/super.img; MD5=023f8ac3ab4096ae3dabf0aa45dcdf49 ;; # pt133 + 8f OPPO init: AOSP charger trigger on qcom (BUGS 152)
    pt133) IMG=$P/port-work/pt133/img/super.img; MD5=e03e06df5690569f75af0371c1c99049 ;; # pt132 + 8d offline charging (BUGS 152) + 8e pen buttons, Pipa Helper app 2.5 (BUGS 153/154)
    pt132) IMG=$P/port-work/pt132/img/super.img; MD5=d3c76dd1afd6a77c0ad6393fda5a2a84 ;; # pt131 + 8c composer clamps plane alpha (BUGS 48)
    pt131) IMG=$P/port-work/pt131/img/super.img; MD5=5293cca9f274d1a2e73289801747f155 ;; # v9.1 = pt130 + 8b face preview rotation from the window (BUGS 147)
    pt130) IMG=$P/port-work/pt130/img/super.img; MD5=d29e2a0c22dcde4a89563399729b72cc ;; # v9.1 = pt129 + 8a helper 2.4 (BUGS 146)
    pt129) IMG=$P/port-work/pt129/img/super.img; MD5=83554bd5b0f67b5a07771f17cdf53219 ;; # v9.1 = pt128 + 7y helper 2.3 + 7z MiSound without the beta4 enabler (BUGS 144, 145)
    pt128)       IMG=$P/port-work/pt128/img/super.img;       MD5=6615f44c1f867097e1c12a7495f5750e ;;   # pt127 + 7x Live blur tile (helper 2.2)
    fs1a)        IMG=$P/port-work/fs1a/img/super.img;        MD5=46e606a175bf53bfa1b6b9ff079a5a29 ;;   # FAILED 2026-11-19 (PixelOS wifi HAL: iface errors, 1 Wi-Fi drop); image deleted
    fs1a2)       IMG=$P/port-work/fs1a2/img/super.img;       MD5=2ba2500a1a61becd8484d769dd11101b ;;   # fs1a without the PixelOS wifi HAL (177 files; BUGS 141)
    pt97)        IMG=$P/port-work/pt97/img/super.img;        MD5=33673ba0fd654cc7844d9632064e2318 ;;   # pt96 + 6w SELinux: perf HAL swapd pause + healthinfo, nandswap caps
    pt96)        IMG=$P/port-work/pt96/img/super.img;        MD5=f2088152ffb4156796893b24c9d5e215 ;;   # pt95 + 6v drop nandswap_dedup (OPPO hybridswap owns the file)
    *)           IMG=$1; MD5=${2:?md5 required for a custom path} ;;
esac
FB=fastboot

[ -f "$IMG" ] || { echo "image not found: $IMG"; echo "(most old build images are deleted; rebuild with maintainer/port/port.sh <tag> <donor-img-dir> [--until <step>], then: sh $0 -y <path> <md5>)"; exit 1; }
echo "image: $IMG"
echo "checking md5 (takes ~30 s)..."
got=$(md5sum "$IMG" | cut -d' ' -f1)
[ "$got" = "$MD5" ] || { echo "md5 mismatch: $got != $MD5, not flashing"; exit 1; }
echo "md5 ok"

if adb devices | grep -qw device; then
    echo "rebooting to bootloader..."
    adb reboot bootloader
fi
echo "waiting for fastboot..."
until $FB devices | grep -q fastboot; do sleep 1; done
$FB getvar product 2>&1 | grep -q pipa || { echo "fastboot device is not pipa, stopping"; exit 1; }

if [ $YES = 1 ]; then ok=y; else printf 'Flash super (slot B, no wipe)? [y/N] '; read -r ok || ok=; fi
[ "$ok" = y ] || { echo "aborted, nothing flashed (tablet stays in fastboot: 'fastboot reboot' to boot)"; exit 1; }
# Sometimes the bootloader answers every slot getvar with "not found" ('Device does not support slots'; seen
# 2026-11-02 and 2026-11-04). One `fastboot reboot bootloader` fixes it.
if ! $FB getvar current-slot 2>&1 | grep -q '^current-slot: '; then
    echo "bootloader does not report slots: rebooting the bootloader once"
    $FB reboot bootloader; sleep 3
    until $FB devices | grep -q fastboot; do sleep 1; done
    $FB getvar current-slot 2>&1 | grep -q '^current-slot: ' || { echo "still no slot info, stopping (nothing flashed)"; exit 1; }
fi
# OTA (BUGS 193): an install or a merge may be pending; a super flash must not leave a Virtual A/B snapshot behind.
# Bootloaders without this command answer with an error: ignored.
$FB snapshot-update cancel 2>&1 | tail -1 || true
$FB set_active b
$FB flash super "$IMG"
$FB set_active b
$FB getvar current-slot 2>&1 | grep current-slot
$FB reboot
echo "flashed. First boot can take a few minutes. If it bootloops: flash the last good build again (sh $0 -y <name>, e.g. the build that ran before; beta4 is only the last resort)"
