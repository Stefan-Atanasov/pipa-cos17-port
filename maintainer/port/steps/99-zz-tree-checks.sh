#!/bin/sh
# Step zz (2026-12-15, user: gotchas as checks): last step of every build. Checks the finished tree for gotchas that
# only show in the built images (docs/GOTCHAS.md). Writes nothing; no set_layer. Keep it the last file in steps/.
#  1 a service name has ONE label in all *service_contexts (two labels = servicemanager stops; pt29 bootloop)
#  2 debug.sf.* set in system/system_ext and again in vendor/odm with another value: vendor/odm win (load order
#    system, system_ext, vendor, odm, product): put SF props in product/etc/build.prop
#  3 use_phase_offsets_as_durations=1 together with a *phase_offset_ns prop hangs SurfaceFlinger
#  4 persist.sys.assert.panic must not ship as true (app logs are for debugging only)
#  5 com.oplus.romupdate must stay (OTA/SOTA plumbing)
# Test without a build: TREE_CHECK_ONLY=<dir with partition folders> sh 99-zz-tree-checks.sh
set -eu
if [ -n "${TREE_CHECK_ONLY:-}" ]; then T=$TREE_CHECK_ONLY; die() { echo "FAIL: $*" >&2; exit 1; }; else . "$PORT/lib.sh"; fi
echo "== zz tree checks"
python3 -I - "$T" <<'PY' || die "tree checks failed (see above)"
import os, re, sys
T = sys.argv[1]
bad = []
def walk(pred, depth=6):
    for root, dirs, files in os.walk(T):
        if root[len(T):].count(os.sep) >= depth:
            dirs[:] = []
        for f in files:
            if pred(f):
                yield os.path.join(root, f)
def part(p):
    return os.path.relpath(p, T).split(os.sep)[0]

# 1 service_contexts
labels = {}
for p in walk(lambda f: f.endswith('service_contexts') and not f.endswith(('hwservice_contexts', 'vndservice_contexts'))):
    for line in open(p, errors='replace'):
        w = line.split('#', 1)[0].split()
        if len(w) >= 2:
            labels.setdefault(w[0], {}).setdefault(w[1], []).append(os.path.relpath(p, T))
for name, ls in labels.items():
    if len(ls) > 1:
        bad.append(f"service {name} has {len(ls)} labels: " + '; '.join(f"{l} in {', '.join(f)}" for l, f in ls.items()))
n_ctx = len(labels)

# build.prop values per partition
props = {}
for p in walk(lambda f: f == 'build.prop' or f.endswith('.prop') and f.startswith('build')):
    for line in open(p, errors='replace'):
        m = re.match(r'\s*([^#=\s]+)\s*=(.*)', line)
        if m:
            props.setdefault(m.group(1), []).append((part(p), m.group(2).strip(), os.path.relpath(p, T)))
# 2 SF props overridden by vendor/odm
for k, vs in props.items():
    if not k.startswith('debug.sf.'):
        continue
    early = [v for v in vs if v[0] in ('system', 'system_ext')]
    late = [v for v in vs if v[0] in ('vendor', 'odm')]
    for e in early:
        for l in late:
            if l[1] != e[1] and not any(v[0] == 'product' for v in vs):
                bad.append(f"{k}={e[1]} in {e[2]} is overridden by {l[1]} in {l[2]}: set it in product/etc/build.prop")
# 3 duration model
if any(v[1] in ('1', 'true') for v in props.get('debug.sf.use_phase_offsets_as_durations', [])) and \
        any(k.endswith('phase_offset_ns') for k in props):
    bad.append("use_phase_offsets_as_durations=1 with *phase_offset_ns props: SurfaceFlinger hangs at boot")
# 4 assert.panic
for v in props.get('persist.sys.assert.panic', []):
    if v[1] == 'true':
        bad.append(f"persist.sys.assert.panic=true in {v[2]}: ship false")
# 5 romupdate
if not any(True for _ in walk(lambda f: 'romupdate' in f.lower() and f.endswith('.apk'), 8)):
    bad.append("no RomUpdate APK in the tree: com.oplus.romupdate must stay")

for b in bad:
    print("FAIL:", b)
print(f"zz: {n_ctx} service names, {len(props)} props checked, {len(bad)} problems")
sys.exit(1 if bad else 0)
PY
