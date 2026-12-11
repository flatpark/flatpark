#!/bin/sh
set -eu
# Runs offline at install time. Stud's download here is upstream's AppImage: an
# ELF stub with a SquashFS filesystem appended. It is never executed or
# mounted; the appended filesystem is unpacked with the appimage-tools stack
# fetched alongside it (appimage-offset finds where the SquashFS starts,
# unsquashfs unpacks from there).
#
# The result is upstream's AppDir at /app/extra/stud. It is a sharun build:
# AppRun is the sharun launcher, which runs AppRun.sh (upstream's hooks, then
# bin/stud); bin/stud resolves the real executable in shared/bin and points
# the loader at the bundle's own libraries in shared/lib, its own glibc
# included. The wrapper execs AppRun; no byte of the vendor payload is
# touched. The desktop file, icons, MIME types and AppStream metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f stud.AppImage ]         || { echo "missing extra-data: stud.AppImage" >&2; exit 1; }
[ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

rm -rf stud appimage-tools

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" stud.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d stud stud.AppImage >/dev/null

# Fail with a clear message when upstream changes its layout, instead of
# shipping an app that cannot start: the AppImage's fixed entry point, the
# launcher it falls back to, the real executable behind it, and Rosemary,
# which runs the Roblox client.
[ -x stud/AppRun ]               || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x stud/bin/stud ]             || { echo "bin/stud missing after unpack" >&2; exit 1; }
[ -x stud/shared/bin/stud ]      || { echo "shared/bin/stud missing after unpack" >&2; exit 1; }
[ -x stud/shared/bin/rosemary ]  || { echo "shared/bin/rosemary missing after unpack" >&2; exit 1; }

rm -rf stud.AppImage appimage-tools.tar.xz appimage-tools
