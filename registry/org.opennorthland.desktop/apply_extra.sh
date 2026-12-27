#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's Linux
# build is an electron-builder AppImage — there is no .deb, .rpm or tarball — so
# this repackages that. An AppImage is not a special format: a type-2 one is an
# ELF stub with a SquashFS filesystem concatenated after it. It never has to be
# executed or FUSE-mounted to read it; the appended filesystem is unpacked
# directly.
#
# Two tools do that, both from the appimage-tools extra-data fetched alongside
# the AppImage:
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
#
# The result is the AppDir, staged whole at a stable path the wrapper execs:
# /app/extra/opennorthland. Its layout is the usual electron-builder one — the
# Chromium launcher, resources/app.asar and resources/app with the web game,
# resources/content with the converted game content, and usr/lib with the few
# libraries the AppImage carries for older hosts.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time — extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f OpenNorthland.AppImage ] || { echo "missing extra-data: OpenNorthland.AppImage" >&2; exit 1; }
[ -f appimage-tools.tar.xz ]  || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine. This
# AppImage's SquashFS records uid 1000; unsquashfs never chowns, and -no-xattrs
# keeps it from trying to set security xattrs it may not set either.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" OpenNorthland.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

rm -rf opennorthland
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d opennorthland OpenNorthland.AppImage >/dev/null

# Which file is the Electron launcher? electron-builder names it after
# executableName, which upstream can change between releases, so read it out of
# the AppDir rather than writing it into this script — pin refreshes are
# automated and a rename would otherwise reach users as a failed install. The
# AppDir's own AppRun names it in a single line:
#
#   BIN="$APPDIR/OpenNorthland"
#
# and the wrapper execs that binary directly under zypak-wrapper instead of
# running the AppRun shell script, so Chromium keeps its internal sandbox.
[ -f opennorthland/AppRun ] || { echo "AppRun missing from the AppDir" >&2; exit 1; }
name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' opennorthland/AppRun | head -n1)"
case "$name" in
    ''|/*|*..*) echo "could not read the launcher name from the AppDir's AppRun" >&2; exit 1 ;;
esac

if [ -x "opennorthland/$name" ]; then
    launcher="$name"
elif [ -x "opennorthland/$name.bin" ]; then
    launcher="$name.bin"
else
    echo "launcher '$name' from AppRun not executable in the AppDir" >&2
    exit 1
fi
[ -f opennorthland/resources/app.asar ] || [ -f opennorthland/resources/app/package.json ] \
    || { echo "resources/app missing in the AppDir" >&2; exit 1; }

# The wrapper reads the resolved name from here rather than hardcoding it. It
# lives beside the app tree, not inside it, so the upstream tree stays as
# shipped.
printf '%s\n' "$launcher" > launcher

# Drop the 830 MiB AppImage and the extractor now that the tree is staged —
# otherwise both sit on the user's disk for the life of the install.
rm -rf OpenNorthland.AppImage appimage-tools.tar.xz appimage-tools
