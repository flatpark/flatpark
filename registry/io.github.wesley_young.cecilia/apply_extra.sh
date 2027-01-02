#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's only
# Linux build is a Velopack AppImage, so this repackages that. A type-2 AppImage
# is an ELF stub with a SquashFS image appended; it is never executed or
# FUSE-mounted. The appimage-tools extra-data supplies
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
# and the AppDir is staged whole at /app/extra/app.

# The install-time runtime may not contain the host's locale; retain UTF-8 for
# archive names.
export LC_ALL=C.UTF-8

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in app.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf app squashfs-root appimage-tools

# --no-same-owner: a system-wide apply_extra runs as root with every capability
# dropped and cannot restore archive ownership. -no-xattrs keeps unsquashfs from
# trying to set xattrs the sandbox does not allow.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" app.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d squashfs-root app.AppImage >/dev/null

# Velopack's AppDir keeps the Electron binary and its resources together in
# usr/bin (cecilia, resources/app.asar, the .pak files, UpdateNix). The wrapper
# execs usr/bin/cecilia directly under zypak-wrapper instead of the AppRun shim.
[ -x squashfs-root/usr/bin/cecilia ] || { echo "usr/bin/cecilia missing from the AppDir" >&2; exit 1; }
[ -f squashfs-root/usr/bin/resources/app.asar ] || { echo "usr/bin/resources/app.asar missing from the AppDir" >&2; exit 1; }

mv squashfs-root app

# Drop the AppImage and the extractor now that the tree is staged.
rm -rf app.AppImage appimage-tools.tar.xz appimage-tools
