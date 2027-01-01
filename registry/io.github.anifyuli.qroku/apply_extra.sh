#!/bin/sh
set -eu

# Runs offline at install time: unpacks the AppImage without running it and
# keeps its tree whole, since the binary finds its Qt through usr/bin/qt.conf
# and an $ORIGIN RUNPATH.
cd "${EXTRA_ROOT:-/app/extra}"

for f in qroku.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf qroku squashfs-root appimage-tools

bsdtar --no-same-owner -xf appimage-tools.tar.xz
offset="$(appimage-tools/bin/appimage-offset qroku.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
appimage-tools/bin/unsquashfs -q -no-xattrs -d squashfs-root -o "$offset" qroku.AppImage >/dev/null

[ -x squashfs-root/usr/bin/qroku ] || { echo "no usr/bin/qroku in the AppImage" >&2; exit 1; }
mv squashfs-root qroku
rm -rf appimage-tools qroku.AppImage appimage-tools.tar.xz
