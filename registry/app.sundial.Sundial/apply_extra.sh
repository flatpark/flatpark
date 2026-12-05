#!/bin/sh
set -eu

# Runs offline at install time. The official AppImage is an ELF stub with a
# SquashFS filesystem appended; it is never executed or mounted. The
# appimage-tools stack finds the SquashFS offset and unpacks the AppDir.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f sundial.AppImage ]      || { echo "missing extra-data: sundial.AppImage" >&2; exit 1; }
[ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

# A system-wide install runs apply_extra as root with capabilities dropped.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" sundial.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

rm -rf sundial
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d sundial sundial.AppImage >/dev/null

[ -x sundial/AppRun ]           || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x sundial/usr/bin/sundial ]  || { echo "usr/bin/sundial missing after unpack" >&2; exit 1; }

rm -rf sundial.AppImage appimage-tools.tar.xz appimage-tools
