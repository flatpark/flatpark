#!/bin/sh
set -eu

# Runs offline at install time: unpacks the AppImage without running it and
# keeps its tree whole, since the binaries find Qt, its plugins and QML through
# $ORIGIN-relative paths and usr/bin/qt.conf inside the AppDir.
cd "${EXTRA_ROOT:-/app/extra}"

for f in kryu.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf kryu squashfs-root appimage-tools

bsdtar --no-same-owner -xf appimage-tools.tar.xz
offset="$(appimage-tools/bin/appimage-offset kryu.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
appimage-tools/bin/unsquashfs -q -no-xattrs -d squashfs-root -o "$offset" kryu.AppImage >/dev/null

for b in kryu-android-sdk-manager kryu; do
    [ -x "squashfs-root/usr/bin/$b" ] || { echo "no usr/bin/$b in the AppImage" >&2; exit 1; }
done
mv squashfs-root kryu
rm -rf appimage-tools kryu.AppImage appimage-tools.tar.xz
