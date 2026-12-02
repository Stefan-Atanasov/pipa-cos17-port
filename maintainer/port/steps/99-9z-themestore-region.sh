#!/bin/sh
# Step 9z (BUGS 232, user 2026-11-28): Theme Store loads its content with any OPPO account country.
# The China Theme Store (com.heytap.themestore 17.11.18, put back as a del-app by 9y) takes the content region from
# the signed-in account; with a non-China account (for example HK) it shows "region mismatch" / "No Data".
# maintainer/themestore/patch_region.py makes UserInfoManager.B() skip the account country (SIM / device region, as
# when signed out); one branch in the dex, OPPO's signing block stays.
# Android checks the APK digest of del-app apps (not SYSTEM), so the patched APK fails there: the app (APK + lib/)
# moves to my_stock/app (system app on a read-only partition: no digest check). The store is then not removable.
# An update of the store from the OPPO App Market replaces the patched copy (then the region problem comes back).
# pt191: the patched APK has versionCode 1711181 (was 1711180). ColorOS installs del-app apps as a copy in /data/app, so
# v10.2 users have the unpatched 1711180 there; Android keeps a /data copy of the same version as an "update" (pt190 did
# not reach them). A higher system version makes Android remove the /data copy at the boot (stock rule).
# v10.4 (BUGS 232 reopened): patch_region.py also skips the SIM country (phone data sharing gave "de"), versionCode
# 1711182: replaces the v10.3 system app 1711181.
# Live test 2026-11-28 on pt189 (overlay on /my_stock/app): signed in with an HK account -> CN tablet catalogue.
#NEEDS: "$HERE/themestore/patch_region.py" "$HERE/ipe-fluid/patch_ipemanager.py"
set -eu
. "$PORT/lib.sh"
STEP=9z

S=$T/system/my_stock/del-app/KeKeThemeSpace
A=$T/system/my_stock/app
[ -f "$S/KeKeThemeSpace.apk" ] || die "no $S/KeKeThemeSpace.apk (9y)"
[ -d "$S/lib/arm64" ] || die "no $S/lib/arm64 (9y)"
[ -d "$A" ] || die "no $A"
[ ! -e "$A/KeKeThemeSpace" ] || die "$A/KeKeThemeSpace exists already"
python3 -I "$HERE/themestore/patch_region.py" "$S/KeKeThemeSpace.apk" "$R/KeKeThemeSpace.apk"
mv "$S" "$A/KeKeThemeSpace"          # same tree: owner, mode and SELinux labels stay (system_file)
cat "$R/KeKeThemeSpace.apk" > "$A/KeKeThemeSpace/KeKeThemeSpace.apk"   # in place: label stays
rm -f "$R/KeKeThemeSpace.apk"
[ ! -e "$S" ] || die "$S still there"
getfattr -n security.selinux --only-values "$A/KeKeThemeSpace/KeKeThemeSpace.apk"; echo
ls -lR "$A/KeKeThemeSpace" | head -20
md5sum "$A/KeKeThemeSpace/KeKeThemeSpace.apk"
set_layer "$STEP"
