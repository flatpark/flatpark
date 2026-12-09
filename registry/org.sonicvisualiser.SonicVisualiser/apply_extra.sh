#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Sonic
# Visualiser's AppImage carries its own Qt 6 (the .deb links the
# distribution's), so this unpacks the AppImage. A type-2 AppImage is an ELF
# stub with a SquashFS appended; it is read here, never run and never
# FUSE-mounted, with the two tools from the appimage-tools extra-data:
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
#
# The AppDir is kept whole at /app/extra/sonic-visualiser: AppRun (which sets
# the library and Qt plugin paths), usr/bin with sonic-visualiser and its
# plugin helpers, usr/lib with Qt and the audio libraries.
#
# The desktop file, icon and metainfo come from the manifest at build time:
# extra-data arrives later, and Flatpak exports only what exists at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in sonic-visualiser.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf sonic-visualiser squashfs-root appimage-tools

# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring an archive's uid/gid would abort the unpack.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" sonic-visualiser.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

# -no-xattrs: with every capability dropped, security xattrs can't be set.
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d squashfs-root sonic-visualiser.AppImage >/dev/null

[ -x squashfs-root/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x squashfs-root/usr/bin/sonic-visualiser ] \
    || { echo "usr/bin/sonic-visualiser missing after unpack" >&2; exit 1; }
mv squashfs-root sonic-visualiser

rm -rf sonic-visualiser.AppImage appimage-tools.tar.xz appimage-tools
