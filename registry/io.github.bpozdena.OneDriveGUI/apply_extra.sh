#!/bin/sh
set -eu

# Runs offline at install time, on two downloads:
#
#   onedrivegui.AppImage  OneDriveGUI's AppImage: an ELF stub with a SquashFS
#                         appended. It is never executed or mounted; the
#                         appimage-tools stack (appimage-offset, unsquashfs)
#                         unpacks the appended filesystem. The AppDir is kept
#                         whole at /app/extra/onedrivegui, since its AppRun and
#                         AppRun.env locate the bundled Python and Qt relative
#                         to it.
#   onedrive.deb          the OneDrive client the GUI drives. Only
#                         usr/bin/onedrive is kept, at
#                         /app/extra/onedrive/bin/onedrive; the wrapper puts
#                         that directory on PATH. The rest of the package
#                         (systemd units, docs, completions) has no use inside
#                         the sandbox.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in onedrivegui.AppImage onedrive.deb appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf onedrivegui onedrive appimage-tools squashfs-root deb-unpack

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" onedrivegui.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d squashfs-root onedrivegui.AppImage >/dev/null
[ -x squashfs-root/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
mv squashfs-root onedrivegui

# A .deb is an ar archive holding data.tar.*; bsdtar reads both layers.
mkdir deb-unpack
bsdtar --no-same-owner -xf onedrive.deb -C deb-unpack
data="$(ls deb-unpack/data.tar.* 2>/dev/null | head -n1)"
[ -n "$data" ] || { echo "no data.tar in onedrive.deb" >&2; exit 1; }
bsdtar --no-same-owner -xf "$data" -C deb-unpack ./usr/bin/onedrive
[ -f deb-unpack/usr/bin/onedrive ] || { echo "usr/bin/onedrive missing from onedrive.deb" >&2; exit 1; }
mkdir -p onedrive/bin
cp deb-unpack/usr/bin/onedrive onedrive/bin/onedrive
chmod 755 onedrive/bin/onedrive

rm -rf deb-unpack appimage-tools onedrivegui.AppImage onedrive.deb appimage-tools.tar.xz
