#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream's Linux
# build is a type-2 AppImage (an ELF stub with a SquashFS appended) holding a
# jpackage image: the native launcher bin/<name>, lib/app with the jars and
# lib/runtime with the bundled Java runtime. It is unpacked directly, never
# executed or mounted, and the AppDir is kept whole at /app/extra/flare. The
# desktop entry, icon and metainfo are installed by the manifest at build
# time.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in flare.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf flare squashfs-root appimage-tools

# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring recorded ownership would abort the unpack.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" flare.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d squashfs-root -o "$offset" flare.AppImage >/dev/null

# AppRun sets BIN="$APPDIR/<name>", a script that execs "$DIR/bin/<name>",
# the jpackage launcher. Read the name from AppRun rather than hardcoding it,
# and check the launcher and its config are there, so a changed layout fails
# the update check instead of shipping an app that can't start. The wrapper
# starts the launcher through the fixed symlink made below.
[ -f squashfs-root/AppRun ] || { echo "AppRun missing from the AppImage" >&2; exit 1; }
name="$(sed -n 's|^BIN="\$APPDIR/\([^"/]*\)"$|\1|p' squashfs-root/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from AppRun" >&2; exit 1; }
[ -x "squashfs-root/bin/$name" ] || { echo "launcher bin/$name not executable" >&2; exit 1; }
[ -f "squashfs-root/lib/app/$name.cfg" ] || { echo "lib/app/$name.cfg missing" >&2; exit 1; }
[ -f squashfs-root/lib/runtime/lib/server/libjvm.so ] \
    || { echo "bundled Java runtime missing" >&2; exit 1; }

mv squashfs-root flare
ln -s "$name" flare/bin/flatpark-launcher
rm -rf appimage-tools flare.AppImage appimage-tools.tar.xz
