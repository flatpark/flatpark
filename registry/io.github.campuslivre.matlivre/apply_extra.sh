#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships a type-2 AppImage (ELF stub +
# SquashFS). It is unpacked, not executed; the wrapper calls AppRun.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in matlivre.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" matlivre.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

rm -rf matlivre
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d matlivre matlivre.AppImage >/dev/null

[ -x matlivre/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x matlivre/usr/bin/matlivre ] || { echo "usr/bin/matlivre missing after unpack" >&2; exit 1; }

rm -rf matlivre.AppImage appimage-tools.tar.xz appimage-tools