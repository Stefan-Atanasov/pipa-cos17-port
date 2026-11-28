#!/bin/sh
# Step 9y (BUGS 230, user 2026-11-28): put back two donor preloads that the beta4 edit list removes as debloat
# (PORT-EDITS.tsv "/my_stock/del-app/KeKeThemeSpace" and "/my_stock/del-app/Music", "remove debloat"):
# * KeKeThemeSpace = Theme Store (com.heytap.themestore): themes, icons, fonts; Settings has 12 and the launcher 5
#   references to it.
# * Music = OPPO Music (com.heytap.music): the only player for local music files; lock screen lyrics.
# Same as 4c (Melody): del-app = preinstalled at the first boot, the user can uninstall it. On a dirty flash ColorOS
# may not install a del-app that is new: then install it from the App Market once.
#NEEDS: "$DONOR_IMG/my_stock.img"
set -eu
. "$PORT/lib.sh"

D=$T/system/my_stock/del-app
[ -d "$D" ] || die "no $D"
for n in KeKeThemeSpace Music; do
    [ -e "$D/$n" ] && die "$D/$n exists already (base step changed?)"
done
python3 -I - "$DONOR_IMG/my_stock.img" "$D" <<'PY'
import os, subprocess, sys
img, d = sys.argv[1:]
# owner, mode and label from another del-app (dir and its APK)
sib = next(n for n in sorted(os.listdir(d)) if os.path.isfile(os.path.join(d, n, n + '.apk')))
sd, sf = os.path.join(d, sib), os.path.join(d, sib, sib + '.apk')
def same(dst, src):
    st = os.stat(src)
    os.chown(dst, st.st_uid, st.st_gid)
    os.chmod(dst, st.st_mode & 0o7777)
    os.setxattr(dst, 'security.selinux', os.getxattr(src, 'security.selinux'))
for n in ('KeKeThemeSpace', 'Music'):
    r = subprocess.run(['dump.erofs', '--cat', f'--path=/del-app/{n}/{n}.apk', img], capture_output=True)
    if r.returncode != 0 or r.stdout[:2] != b'PK':
        sys.exit(f'cannot read /del-app/{n}/{n}.apk from the donor my_stock image')
    md = os.path.join(d, n)
    os.mkdir(md)
    same(md, sd)
    f = os.path.join(md, n + '.apk')
    open(f, 'wb').write(r.stdout)
    same(f, sf)
    # the donor ships the native libraries next to the APK (lib/arm64), as the other my_stock apps with libs
    ls = subprocess.run(['dump.erofs', '--ls', f'--path=/del-app/{n}/lib/arm64', img], capture_output=True, text=True)
    libs = [l.split()[-1] for l in ls.stdout.splitlines()[1:] if l.split() and l.split()[-1].endswith('.so')]
    if not libs:
        sys.exit(f'no lib/arm64 in /del-app/{n} of the donor')
    for sub in ('lib', 'lib/arm64'):
        os.mkdir(os.path.join(md, sub))
        same(os.path.join(md, sub), sd)
    for so in libs:
        b = subprocess.run(['dump.erofs', '--cat', f'--path=/del-app/{n}/lib/arm64/{so}', img], capture_output=True)
        if b.returncode != 0 or b.stdout[:4] != b'\x7fELF':
            sys.exit(f'cannot read /del-app/{n}/lib/arm64/{so}')
        lf = os.path.join(md, 'lib', 'arm64', so)
        open(lf, 'wb').write(b.stdout)
        same(lf, sf)
    print(f'added my_stock/del-app/{n}/{n}.apk ({len(r.stdout)} bytes) + {len(libs)} libs, label from {sib}')
PY
