#!/bin/sh
set -eu

# Runs offline at install time. Blick's download here is upstream's AppImage: an
# ELF stub with a SquashFS filesystem appended. It is never executed or
# mounted; the appended filesystem is unpacked with the appimage-tools stack
# fetched alongside it (appimage-offset finds where the SquashFS starts,
# unsquashfs unpacks from there).
#
# The result is upstream's AppDir at /app/extra/blick. It is a sharun build:
# AppRun is the sharun launcher, which runs AppRun.sh (upstream's hooks, then
# bin/blick); bin/blick resolves the real executable in shared/bin and points
# the loader at the bundle's own libraries in shared/lib, its own glibc
# included. The wrapper execs AppRun; no byte of the vendor payload is
# touched. The desktop file, icons, D-Bus service and AppStream metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f blick.AppImage ]        || { echo "missing extra-data: blick.AppImage" >&2; exit 1; }
[ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }

rm -rf blick appimage-tools

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" blick.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d blick blick.AppImage >/dev/null

# Fail with a clear message when upstream changes its layout, instead of
# shipping an app that cannot start: the AppImage's fixed entry point, the
# launcher it falls back to, and the real executable behind it.
[ -x blick/AppRun ]            || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x blick/bin/blick ]         || { echo "bin/blick missing after unpack" >&2; exit 1; }
[ -x blick/shared/bin/blick ]  || { echo "shared/bin/blick missing after unpack" >&2; exit 1; }
# The image loaders the manifest links into /app/bin by name.
for l in glycin-heif glycin-image-rs glycin-jxl glycin-svg; do
    [ -x "blick/bin/$l" ] || { echo "bin/$l missing after unpack" >&2; exit 1; }
done

rm -rf blick.AppImage appimage-tools.tar.xz appimage-tools
