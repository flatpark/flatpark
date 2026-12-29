#!/bin/sh
set -eu

# Runs offline at install time: unpacks the AppImage without running it and
# keeps its tree whole, since the binary finds its plugins through
# $ORIGIN-relative paths inside the AppDir.
cd "${EXTRA_ROOT:-/app/extra}"

for f in koemori.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf koemori squashfs-root appimage-tools

bsdtar --no-same-owner -xf appimage-tools.tar.xz
offset="$(appimage-tools/bin/appimage-offset koemori.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
appimage-tools/bin/unsquashfs -q -no-xattrs -d squashfs-root -o "$offset" koemori.AppImage >/dev/null

[ -x squashfs-root/usr/bin/koemori ] || { echo "no usr/bin/koemori in the AppImage" >&2; exit 1; }
mv squashfs-root koemori
rm -rf appimage-tools koemori.AppImage appimage-tools.tar.xz
