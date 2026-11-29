#!/usr/bin/env python3
"""Patch baksmali output of Mi Canvas 3.1.7 (sm1 = classes.dex ... sm4 = classes4.dex) for a normal app on ColorOS.
Each rule must hit exactly the expected number of places, or the script stops (other app version = check by hand).
Usage: patch_smali.py <dir with sm1..sm4>"""
import os, re, sys

D = sys.argv[1]
C = 'Lpipa/micanvas/Compat;'
RULES = [
    # (dex dir, regex, replacement, expected hits, why)
    ('sm1', r'iget (\w+), (\w+), Landroid/graphics/Outline;->mMode:I',
     r'invoke-static {\2}, ' + C + r'->outlineMode(Landroid/graphics/Outline;)I\n\n    move-result \1', 2,
     'hidden Outline.mMode (MIUI blur tint)'),
    ('sm1', r'iget-object (\w+), (\w+), Landroid/graphics/Outline;->mPath:Landroid/graphics/Path;',
     r'const/4 \1, 0x0', 2, 'hidden Outline.mPath, unreachable after outlineMode (never 2)'),
    ('sm1', r'invoke-super \{(\w+)\}, Landroid/(?:view/View|widget/FrameLayout|widget/LinearLayout|widget/RelativeLayout);->damageInParent\(\)V',
     r'invoke-static {\1}, ' + C + r'->damageInParent(Landroid/view/View;)V', 4, 'hidden View.damageInParent'),
    ('sm1', r'invoke-virtual \{\w+\}, Landroid/view/View;->getViewRootImpl\(\)Landroid/view/ViewRootImpl;\s*move-result-object (\w+)',
     r'const/4 \1, 0x0', 1, 'hidden View.getViewRootImpl: null = no MIUI backdrop blur (needs MiuiCompositionSamplingListener)'),
    ('sm1', r'(\.method public final IlIlIii11ιli\(ILandroid/graphics/BlendMode;\)V\s+\.registers 4)',
     r'\1\n\n    invoke-static {p1, p2}, ' + C + r'->layerColor(ILandroid/graphics/BlendMode;)I\n\n    move-result p1', 1,
     'blur tint: plain color layer opaque = solid panel (no MIUI blur behind it on ColorOS)'),
    ('sm2', r'invoke-virtual \{\w+, \w+\}, Landroid/webkit/WebSettings;->setAppCachePath\(Ljava/lang/String;\)V',
     'nop', 1, 'WebSettings.setAppCachePath removed in API 33'),
    ('sm2', r'(\.method public static l1li1ilIι1\(\)Z\s+\.registers 3\s+invoke-static \{\}, LIiIιliιiIi/l1lIιιI;->l1IIiiι\(\)Z\s+move-result v0)',
     r'\1\n\n    const/4 v0, 0x1', 1,
     'network permission "accepted" = true, as on Xiaomi global builds (else: MIUI Security Center privacy screen, crash)'),
    # Xiaomi File Manager is hard-coded (PDF import: PICK */*; after export "Save": open the folder). Not on ColorOS
    # -> ActivityNotFoundException crash. ColorOS File Manager handles the same PICK intent (SinglePickerActivity).
    ('sm2', r'"com\.android\.fileexplorer\.activity\.FileActivity"',
     '"com.oplus.filemanager.filechoose.ui.singlepicker.SinglePickerActivity"', 4, 'Xiaomi Files picker -> ColorOS Files picker'),
    ('sm2', r'"com\.android\.fileexplorer\.(?:MainActivity|FileExplorerTabActivity)"',
     '"com.oplus.filemanager.main.ui.MainActivity"', 4, 'Xiaomi Files main -> ColorOS Files main'),
    ('sm2', r'"com\.(?:android\.fileexplorer|mi\.android\.globalFileexplorer)"', '"com.coloros.filemanager"', 11,
     'Xiaomi Files package (CN, global) -> ColorOS Files'),
    # PDF import (class Il1ιi11.l1IIiiι): ColorOS Files' picker returns its result in a form the app does not read
    # (the app sees "cancel"). Launch the system document picker instead: content URI in getData().
    ('sm2:Il1ιi11/l1IIiiι.smali', r'invoke-virtual \{(\w+), (\w+)\}, Landroidx/activity/result/ActivityResultLauncher;->launch\(Ljava/lang/Object;\)V',
     r'invoke-static {\2}, ' + C + r'->pdfPick(Landroid/content/Intent;)Landroid/content/Intent;\n\n    move-result-object \2\n\n    invoke-virtual {\1, \2}, Landroidx/activity/result/ActivityResultLauncher;->launch(Ljava/lang/Object;)V',
     2, 'PDF import -> system document picker (OPEN_DOCUMENT application/pdf)'),
    # PDF import result: the app checks Uri.getPath() ends with ".pdf"; a document-picker content URI has no file
    # name ("not pdf" toast). The picker offers only application/pdf, so the check gets a ".pdf" path.
    ('sm2:I11iιI1il/l1IIiiι.smali', r'invoke-virtual \{(\w+)\}, Landroid/net/Uri;->getPath\(\)Ljava/lang/String;(\s+move-result-object (\w+)\s+invoke-static \{\3\}, Ltd/l1IIiiι;->liiιιIl1i\(Ljava/lang/String;\)Z)',
     r'invoke-static {\1}, ' + C + r'->pdfPath(Landroid/net/Uri;)Ljava/lang/String;\2', 1, 'PDF import: ".pdf" check on content URIs'),
    # Title from a path (td.l1IIiiι.lI1lill1): substring(lastIndexOf("/")+1, lastIndexOf(".")) crashes on a content
    # URI (dot only in the authority). Compat.titleSub: same result for paths, display name for content URIs.
    ('sm4:td/l1IIiiι.smali', r'(?s)(\.method public static lI1lill1\(Ljava/lang/String;\)Ljava/lang/String;(?:(?!\.end method).)*?)invoke-virtual \{p0, v1, v0\}, Ljava/lang/String;->substring\(II\)Ljava/lang/String;',
     r'\1invoke-static {p0, v1, v0}, ' + C + r'->titleSub(Ljava/lang/String;II)Ljava/lang/String;', 1,
     'title from PDF URI without crash (display name)'),
    # Eyedropper screenshot (I1Il1lιι.lI1lill1): Android 14+ path = IWindowManager.captureDisplay (system only on
    # ColorOS: "Can't use color picker on this page"). Compat.screenshot copies the app's own window (PixelCopy).
    ('sm2:I1Il1lιι/lI1lill1.smali', r'(?s)(\.method public static lιIil11\(Landroid/content/Context;\)Landroid/graphics/Bitmap;(?:(?!\.end method).)*?)invoke-static \{p0\}, LI1Il1lιι/lI1lill1;->l1IIiiι\(Landroid/content/Context;\)Landroid/graphics/Bitmap;',
     r'\1invoke-static {p0}, ' + C + r'->screenshot(Landroid/content/Context;)Landroid/graphics/Bitmap;', 1,
     'eyedropper: app window copy instead of system screen capture'),
    # Search screen (SearchActivity, own layout, no miuix action bar): edge-to-edge, its search bar sits under the
    # status bar (MIUI pads it for its apps, ColorOS does not). Compat.padStatusBar adds the inset as top padding.
    ('sm2:com/miui/creation/ui/activity/SearchActivity.smali', r'(\.method public onCreate\(Landroid/os/Bundle;\)V\s+\.registers 5\s+invoke-super \{p0, p1\}, Lmiuix/appcompat/app/AppCompatActivity;->onCreate\(Landroid/os/Bundle;\)V)',
     r'\1\n\n    invoke-static {p0}, ' + C + r'->padStatusBar(Landroid/app/Activity;)V', 1, 'search screen: status bar padding'),
    # Eyedropper: "Display over other apps" request without a package opens the list of all apps; open Mi Canvas's switch.
    ('sm2', r'(const-string v1, "android\.settings\.action\.MANAGE_OVERLAY_PERMISSION"\s+invoke-direct \{v0, v1\}, Landroid/content/Intent;-><init>\(Ljava/lang/String;\)V)',
     r'\1\n\n    const-string v1, "package:com.miui.creation"\n\n    invoke-static {v1}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;\n\n    move-result-object v1\n\n    invoke-virtual {v0, v1}, Landroid/content/Intent;->setData(Landroid/net/Uri;)Landroid/content/Intent;',
     1, 'overlay permission request with package:com.miui.creation (eyedropper)'),
    ('sm3', r'invoke-virtual \{(\w+), \w+\}, Landroid/content/Context;->getContentResolverForUser\(Landroid/os/UserHandle;\)Landroid/content/ContentResolver;',
     r'invoke-virtual {\1}, Landroid/content/Context;->getContentResolver()Landroid/content/ContentResolver;', 1,
     'hidden Context.getContentResolverForUser (one user)'),
    ('sm3', r'new-instance (\w+), Landroid/os/UserHandle;\s*invoke-direct \{\1, (\w+)\}, Landroid/os/UserHandle;-><init>\(I\)V',
     r'invoke-static {\2}, ' + C + r'->userHandle(I)Landroid/os/UserHandle;\n\n    move-result-object \1', 1,
     'hidden UserHandle(int)'),
    ('sm4', r'Landroid/app/ActivityOptions;->(make(?:MiuiClipAnimation|MiuiRoundAnimation|ScaleUpAnimationFromRoundedView|ScaleUpDown)\()',
     C + r'->\1', 4, 'MIUI-only ActivityOptions transitions'),
]

files = {}
def load(sub):
    if ':' in sub:  # one file: "smN:path/in/dex.smali"
        d, rel = sub.split(':', 1)
        return [os.path.join(D, d, rel)]
    if sub not in files:
        fs = []
        for root, _, names in os.walk(os.path.join(D, sub)):
            fs += [os.path.join(root, n) for n in names if n.endswith('.smali')]
        files[sub] = fs
    return files[sub]

changed = {}
for sub, pat, rep, want, why in RULES:
    rx = re.compile(pat)
    hits = 0
    for f in load(sub):
        txt = changed.get(f) or open(f, encoding='utf-8').read()
        new, n = rx.subn(rep, txt)
        if n:
            hits += n
            changed[f] = new
    if hits != want:
        sys.exit(f'{sub}: {hits} hits, expected {want}: {why}')
    print(f'{sub}: {hits}x {why}')
for f, txt in changed.items():
    open(f, 'w', encoding='utf-8').write(txt)
