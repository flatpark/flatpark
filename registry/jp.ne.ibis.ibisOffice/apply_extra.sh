#!/bin/sh
set -eu

# Runs offline at install time. ibisOffice's x86_64 Linux download is an
# AppImage: an ELF stub with a SquashFS filesystem appended. It is never
# executed or mounted; the appended filesystem is unpacked with the
# appimage-tools stack fetched alongside it (appimage-offset finds where the
# SquashFS starts, unsquashfs unpacks from there).
#
# The result is the AppDir at /app/extra/ibisoffice. The wrapper runs
# usr/bin/ibisOffice from it (AppRun is a symlink to that binary); the binary
# finds usr/lib/libibis_vba.so and usr/share/ibisOffice beside itself, so the
# tree is kept whole. The desktop entry, icon, MIME data and metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in ibisoffice.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf ibisoffice squashfs-root appimage-tools

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" ibisoffice.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d squashfs-root ibisoffice.AppImage >/dev/null

[ -x squashfs-root/usr/bin/ibisOffice ]     || { echo "usr/bin/ibisOffice missing after unpack" >&2; exit 1; }
[ -f squashfs-root/usr/lib/libibis_vba.so ] || { echo "usr/lib/libibis_vba.so missing after unpack" >&2; exit 1; }
[ -d squashfs-root/usr/share/ibisOffice ]   || { echo "usr/share/ibisOffice missing after unpack" >&2; exit 1; }

mv squashfs-root ibisoffice
rm -rf appimage-tools ibisoffice.AppImage appimage-tools.tar.xz
