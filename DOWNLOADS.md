# Downloads

All current links in one place. Updated 2026-12-02. Current release: **v10.4** (2026-12-02, over-the-air update of v10 to v10.3: Pipa Helper > System > Updates). PC package: **v10.3** (2026-11-30); after a PC flash of v10.3, install v10.4 in Pipa Helper.

## ROM

| Build | SourceForge (recommended) | Google Drive | Pixeldrain / Gofile (fast) | md5 of the .7z |
|---|---|---|---|---|
| **v10.3** | [ColorOS17-Port-pipa-v10.3-20261130.7z](https://sourceforge.net/projects/pipa-cos17-port/files/Releases/v10.3/ColorOS17-Port-pipa-v10.3-20261130.7z/download) | [Drive folder](https://drive.google.com/drive/folders/1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech?usp=sharing) | https://pixeldrain.com/u/AqCAqejL | `05745df57567f32b5305bf911f43530b` |
| v10 (previous) | [ColorOS17-Port-pipa-v10-20261127.7z](https://sourceforge.net/projects/pipa-cos17-port/files/Releases/v10/ColorOS17-Port-pipa-v10-20261127.7z/download) | [Drive folder](https://drive.google.com/drive/folders/1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech?usp=sharing) | https://pixeldrain.com/u/7igGZUfx / https://gofile.io/d/BXHw34tc | `fc7670d1dee492333aac27a7f4b7e998` |
| v9.3 | [ColorOS17-Port-pipa-v9.3-20261121.7z](https://sourceforge.net/projects/pipa-cos17-port/files/Releases/v9.3/ColorOS17-Port-pipa-v9.3-20261121.7z/download) | [Drive folder](https://drive.google.com/drive/folders/1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech?usp=sharing) | https://gofile.io/d/D5iyheCj | `3428d66f4258823c3cee1c75a72ea982` |
| **v9.3-noenc** (experimental) | [ColorOS17-Port-pipa-v9.3-noenc-20261123.7z](https://sourceforge.net/projects/pipa-cos17-port/files/Releases/v9.3/ColorOS17-Port-pipa-v9.3-noenc-20261123.7z/download) | [Drive folder](https://drive.google.com/drive/folders/1Kd7b5rWhc0WC5Io_fCQKGUZ7yncnyech?usp=sharing) | https://gofile.io/d/Fqn9Po3L | `99d9ea65a053516c2197b6b5a2157511` |

- **Which build?** Take **v10.3** for a PC flash: a clean install, an update from v9.x (`1`, keep data), or a Linux dual boot (the update over the air writes slot A, where the Linux boot image is; the flash script writes boot and dtbo only to slot B on `1`). Already on v10 to v10.3 without dual boot: Pipa Helper > System > Updates > Install update (v10.4), no PC. After a PC flash of v10.3, install v10.4 the same way. Take v9.3-noenc only for dual boot with Linux: it has no `/data` encryption, it was not booted by the maintainer, and it needs a clean flash (`2`, then `ERASE`). See [DUALBOOT-LINUX.md](DUALBOOT-LINUX.md).
- **All releases:** https://sourceforge.net/projects/pipa-cos17-port/files/Releases/ (one folder per release).
- **Gofile** deletes files after some time without downloads. If a Gofile link has expired, use SourceForge or Drive.
- **Check the download:** compare the md5 of the `.7z` with the table. The package has a `SHA256SUMS` file for the files inside.
- **Install:** unpack the `.7z` and read `README-FLASH.txt`. The [README](README.md#download-and-install) has the steps.

## Extras

- **Modules: none needed.** v10 has root (SukiSU Nova) and all fixes built in. Do not install old pipa modules or performance modules (Uperf and similar).
- **susfs root hiding (optional):** `pipa-susfs-v1.0.zip`, in the package folder `extras/` and in the Drive folder `modules/`.
- **SukiSU Nova manager app:** in the package folder `extras/`, or https://github.com/SukiSU-Nova/SukiSU-Nova/releases/download/v3.0.0/SukiSU_Nova_v3.0.0_35000-arm64-v8a-release.apk
- **Screenshots** of the ROM and Pipa Helper (v9.2): https://drive.google.com/drive/folders/1StUhuz_dL07ydvdHJ1SriYAR-_zObTJ5

## Help and source

- **Report a bug:** https://github.com/Stefan-Atanasov/pipa-cos17-port/issues/new/choose
- **Known issues:** [KNOWN-ISSUES.md](KNOWN-ISSUES.md)
- **Support group (Telegram):** https://t.me/cosforpipa
- **Port source (this repository):** https://github.com/Stefan-Atanasov/pipa-cos17-port
- **Kernel source:** https://github.com/Stefan-Atanasov/kernel_xiaomi_pipa_cos17 (branch `oppo`)
