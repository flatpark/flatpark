#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Stickler's .deb is a plain usr tree:
# usr/lib/stickler (the app, its wheels per Python version, uv), usr/share/stickler/adapters (the
# models' sources), usr/share/{fonts,icons,locale}. The whole tree stays together at
# /app/extra/stickler, because Stickler finds its translations and icons from where its own
# package lies (<prefix>/lib/stickler -> <prefix>/share). PyYAML's wheel is a zip, unpacked to
# /app/extra/pyyaml. The desktop file, icon and metainfo come from the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in stickler.deb pyyaml.whl; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

rm -rf stage stickler pyyaml
mkdir stage pyyaml
# The runtime has no ar or dpkg; bsdtar reads the .deb's ar container directly. --no-same-owner:
# a system-wide install runs this as root without capabilities.
bsdtar -xOf stickler.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
for p in usr/lib/stickler/stickler_gtk/main.py usr/lib/stickler/bin/uv usr/share/stickler/adapters; do
    [ -e "stage/$p" ] || { echo "not in the .deb: $p" >&2; exit 1; }
done
mv stage/usr stickler

bsdtar --no-same-owner -xf pyyaml.whl -C pyyaml
[ -f pyyaml/yaml/__init__.py ] || { echo "not in the wheel: yaml/__init__.py" >&2; exit 1; }

rm -rf stage stickler.deb pyyaml.whl
