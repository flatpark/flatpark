#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's Linux
# build is an electron-builder AppImage — there is no .deb, .rpm or tarball — so
# this repackages that. A type-2 AppImage is an ELF stub with a SquashFS
# filesystem concatenated after it. It is never executed and never FUSE-mounted.
#
# Two tools do that, both from the appimage-tools extra-data fetched alongside
# the AppImage:
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
#
# The result is the AppDir, staged whole at /app/extra/premation. The desktop
# file, icon and AppStream metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f premation.AppImage ]    || { echo "missing extra-data: premation.AppImage" >&2; exit 1; }
[ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
# unsquashfs never chowns, and -no-xattrs keeps it from trying to set security
# xattrs it may not set either.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" premation.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

rm -rf premation
"$tools/unsquashfs" -no-xattrs -o "$offset" -d premation premation.AppImage

# electron-builder names the launcher after the package name, which upstream
# can change between releases, so read it out of the AppDir. The AppDir's own
# AppRun names it in one line:
#
#   BIN="$APPDIR/motion-editor"
#
# The wrapper execs that ELF under zypak-wrapper instead of AppRun, so Chromium
# keeps its internal sandbox. AppRun would add --no-sandbox when user
# namespaces are missing; this package does not.
[ -f premation/AppRun ] || { echo "AppRun missing from the AppDir" >&2; exit 1; }
name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' premation/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from the AppDir's AppRun" >&2; exit 1; }

if [ -x "premation/$name.bin" ]; then
    launcher="$name.bin"
elif [ -x "premation/$name" ]; then
    launcher="$name"
else
    echo "launcher '$name' from AppRun not executable in the AppDir" >&2
    exit 1
fi
[ -x premation/resources/engine/premation-engine ] || { echo "premation-engine missing in the AppDir" >&2; exit 1; }

# The wrapper reads the resolved name from here rather than hardcoding it. It
# lives beside the app tree, not inside it, so the upstream tree stays as
# shipped.
printf '%s\n' "$launcher" > launcher

rm -rf premation.AppImage appimage-tools.tar.xz appimage-tools
