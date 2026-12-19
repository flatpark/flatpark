#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Stickler's archive is one tar below one
# top folder: lib/stickler (the app and every wheel it needs, PyYAML too, uv in bin/) and share/
# (the models' sources, fonts, icons, translations). The folder stays together at
# /app/extra/stickler, because Stickler finds its translations and icons from where its own
# package lies (<prefix>/lib/stickler -> <prefix>/share). The desktop file, icon and metainfo
# come from the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f stickler.tar.gz ] || { echo "missing extra-data: stickler.tar.gz" >&2; exit 1; }

rm -rf stickler
mkdir stickler
# --no-same-owner: a system-wide install runs this as root without capabilities.
bsdtar --no-same-owner --strip-components=1 -xf stickler.tar.gz -C stickler
for p in lib/stickler/stickler_gtk/main.py lib/stickler/bin/uv lib/stickler/yaml/__init__.py \
        share/stickler/adapters; do
    [ -e "stickler/$p" ] || { echo "not in the archive: $p" >&2; exit 1; }
done

rm -f stickler.tar.gz
