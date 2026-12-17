#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# Immich-Go GUI for Linux as an AppImage, so this repackages that download. The
# app launches immich-go in an external terminal and the runtime ships no
# terminal emulator, so this also unpacks Debian's alacritty package.
#
# A type-2 AppImage is an ELF stub with a SquashFS filesystem appended; it is
# read directly here, never executed and never FUSE-mounted, with the two tools
# from the appimage-tools extra-data:
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
#
# The runtime has no ar or dpkg, but bsdtar reads the .deb ar container
# directly; the package tree (including Debian's copyright file) is staged
# under alacritty/. Its shared libraries and terminfo are already in the
# runtime.
#
# The desktop entry, icon and AppStream metainfo are shipped by the manifest at
# build time — extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f immich-go-gui.AppImage ] || { echo "missing extra-data: immich-go-gui.AppImage" >&2; exit 1; }
[ -f alacritty.deb ] || { echo "missing extra-data: alacritty.deb" >&2; exit 1; }
[ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" immich-go-gui.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

rm -rf immich-go-gui alacritty
# -no-xattrs: the apply_extra sandbox has all capabilities dropped and cannot
# set security xattrs.
"$tools/unsquashfs" -no-xattrs -o "$offset" -d immich-go-gui immich-go-gui.AppImage
[ -x immich-go-gui/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x immich-go-gui/usr/bin/Immich-Go-GUI ] || { echo "Immich-Go-GUI binary missing after unpack" >&2; exit 1; }

mkdir -p alacritty
bsdtar -xOf alacritty.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C alacritty
[ -x alacritty/usr/bin/alacritty ] || { echo "alacritty binary missing after unpack" >&2; exit 1; }

rm -rf immich-go-gui.AppImage appimage-tools.tar.xz appimage-tools alacritty.deb
