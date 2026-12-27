#!/bin/sh
set -eu

# Runs offline at install time. LearnHarness's Linux build is an electron-builder
# AppImage: an ELF stub with a SquashFS appended. It is never run; the
# SquashFS is unpacked with the appimage-tools extra-data, and the AppDir is
# kept whole at /app/extra/learnharness, unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in learnharness.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf learnharness squashfs-root appimage-tools launcher

# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring recorded owners would abort the unpack.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin

offset="$("$tools/appimage-offset" learnharness.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d squashfs-root -o "$offset" learnharness.AppImage >/dev/null

# electron-builder names the launcher after executableName, which upstream can
# change; the AppDir's AppRun names it (BIN="$APPDIR/learnharness"). Read it there
# rather than hardcoding it, and record it for the wrapper.
name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' squashfs-root/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from AppRun" >&2; exit 1; }
if [ -x "squashfs-root/$name.bin" ]; then
    launcher="$name.bin"
elif [ -x "squashfs-root/$name" ]; then
    launcher="$name"
else
    echo "launcher '$name' from AppRun is not executable in the AppDir" >&2; exit 1
fi
[ -f squashfs-root/resources/app.asar ] && [ -d squashfs-root/resources/server ] || {
    echo "resources/app.asar or resources/server missing in the AppDir" >&2; exit 1; }

mv squashfs-root learnharness
printf '%s\n' "$launcher" > launcher
rm -rf appimage-tools learnharness.AppImage appimage-tools.tar.xz
