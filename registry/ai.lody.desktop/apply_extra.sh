#!/bin/sh
set -eu

# Runs offline at install time. Lody's electron-builder AppImage is unpacked
# without running it: appimage-offset finds where the appended SquashFS starts
# and unsquashfs extracts the AppDir, kept whole at /app/extra/lody.
#
# The AppImage is used rather than the .deb of the same release: the .deb ships
# resources/package-type, which turns on electron-updater's .deb installer,
# while the AppImage tree has none and, with no APPIMAGE variable set, its
# updater stays off and Flatpak handles updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in lody.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf lody squashfs-root appimage-tools launcher

# --no-same-owner: a system-wide install runs this as root without
# capabilities, so restoring the archive's owner would fail.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" lody.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d squashfs-root -o "$offset" lody.AppImage >/dev/null

# electron-builder names the launcher after executableName, which upstream can
# change between releases; the AppDir's AppRun names it as BIN="$APPDIR/<name>".
[ -f squashfs-root/AppRun ] || { echo "AppRun missing from the AppDir" >&2; exit 1; }
name="$(sed -n 's|^BIN="\$APPDIR/\([^"/]*\)".*|\1|p' squashfs-root/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from AppRun" >&2; exit 1; }
[ -x "squashfs-root/$name" ] || { echo "launcher '$name' from AppRun is not executable" >&2; exit 1; }
[ -f squashfs-root/resources/app.asar ] || { echo "resources/app.asar missing in the AppDir" >&2; exit 1; }

mv squashfs-root lody
# Beside the app tree, not inside it: the wrapper reads the launcher name here.
printf '%s\n' "$name" > launcher

rm -rf appimage-tools lody.AppImage appimage-tools.tar.xz
