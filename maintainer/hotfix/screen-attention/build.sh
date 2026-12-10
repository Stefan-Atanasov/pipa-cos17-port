#!/bin/sh
cd "$(dirname "$0")" && cp ../../overlays/framework/out/PipaFrameworkOverlay.apk src/pfo.apk && mkdir -p out && rm -f out/*.zip && python3 -I -c "import shutil; shutil.make_archive('out/pipa-v12.1-screen-attention-hotfix', 'zip', 'src')" && md5sum out/*.zip
