#!/bin/sh
set -eu

# Runs offline at install time: unpacks the AppImage without running it and
# keeps its tree whole, since the binary finds its Qt through usr/bin/qt.conf
# and an $ORIGIN RUNPATH.
cd "${EXTRA_ROOT:-/app/extra}"

for f in suzune.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf suzune squashfs-root appimage-tools

bsdtar --no-same-owner -xf appimage-tools.tar.xz
offset="$(appimage-tools/bin/appimage-offset suzune.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
appimage-tools/bin/unsquashfs -q -no-xattrs -d squashfs-root -o "$offset" suzune.AppImage >/dev/null

[ -x squashfs-root/usr/bin/suzune ] || { echo "no usr/bin/suzune in the AppImage" >&2; exit 1; }
mv squashfs-root suzune
rm -rf appimage-tools suzune.AppImage appimage-tools.tar.xz
