#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The upstream .deb's
# only payload we need is usr/bin/kova, a single self-contained Tauri binary
# with its web assets embedded. Stage it at /app/extra/kova/kova for the
# wrapper. The desktop file, icon and metainfo ship with the manifest at build
# time, since extra-data arrives later on the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f kova.deb ] || { echo "missing extra-data: kova.deb" >&2; exit 1; }

# The Platform runtime has no ar/dpkg; bsdtar reads the .deb ar container and
# the inner data.tar (compression auto-detected).
rm -rf stage kova
mkdir stage
# --no-same-owner: a system-wide install runs apply_extra as root with all
# capabilities dropped, so restoring recorded uid/gid would abort the unpack.
bsdtar -xOf kova.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/kova ] || { echo "kova binary not found in .deb" >&2; exit 1; }
mkdir kova
mv stage/usr/bin/kova kova/kova
rm -rf stage kova.deb
chmod +x kova/kova
