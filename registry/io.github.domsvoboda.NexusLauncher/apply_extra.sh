#!/bin/sh
set -eu
# Unpacks upstream's electron-builder AppImage offline (see
# docs/packagers/formats/appimage.md) and records the Electron launcher name.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
for f in nexus.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf nexus squashfs-root appimage-tools launcher
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
offset="$("$tools/appimage-offset" nexus.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d nexus nexus.AppImage >/dev/null
# AppRun names the launcher as BIN="$APPDIR/<name>"; the real ELF is <name>.bin.
name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' nexus/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from AppRun" >&2; exit 1; }
if [ -x "nexus/$name.bin" ]; then launcher="$name.bin"
elif [ -x "nexus/$name" ]; then launcher="$name"
else echo "launcher '$name' not executable" >&2; exit 1; fi
[ -f nexus/resources/app.asar ] || { echo "resources/app.asar missing" >&2; exit 1; }
printf '%s\n' "$launcher" > launcher
rm -rf nexus.AppImage appimage-tools.tar.xz appimage-tools
