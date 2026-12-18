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
#   onedrive.deb          the OneDrive client the GUI drives. usr/bin/onedrive
#                         is kept at /app/extra/onedrive/bin/onedrive (the
#                         wrapper puts that directory on PATH), and the
#                         package's copyright file at
#                         /app/extra/onedrive/share/doc/onedrive/copyright, so
#                         the client's licence travels with it. The client's
#                         notification icon (onedrive-notifications.svg) is
#                         kept too, at /app/extra/onedrive/share/icons/...;
#                         the wrapper hands it to the host's icon theme. The
#                         GUI starts and stops the client itself, so the
#                         systemd units go, as do the other docs and the shell
#                         completions.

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
bsdtar --no-same-owner -xf "$data" -C deb-unpack \
    ./usr/bin/onedrive ./usr/share/doc/onedrive/copyright \
    || { echo "onedrive.deb lacks usr/bin/onedrive or its copyright file" >&2; exit 1; }
[ -f deb-unpack/usr/bin/onedrive ] || { echo "usr/bin/onedrive missing from onedrive.deb" >&2; exit 1; }
[ -f deb-unpack/usr/share/doc/onedrive/copyright ] || { echo "copyright file missing from onedrive.deb" >&2; exit 1; }
mkdir -p onedrive/bin onedrive/share/doc/onedrive
cp deb-unpack/usr/bin/onedrive onedrive/bin/onedrive
chmod 755 onedrive/bin/onedrive
cp deb-unpack/usr/share/doc/onedrive/copyright onedrive/share/doc/onedrive/copyright
chmod 644 onedrive/share/doc/onedrive/copyright

# The icon the client names in its notifications. Only cosmetic: a .deb without
# it still installs, and the notifications show a placeholder icon.
#
# TEMPORARY. Copying this icon into the user's hicolor theme (onedrivegui-
# wrapper) leaves a file on the host after the app is uninstalled. Upstream
# agreed to a cleaner fix: the client will read the icon name from
# ONEDRIVE_NOTIFICATION_ICON (abraunegg/onedrive#4016). Once a client with it
# is pinned here, retire the copy in two steps:
#
#   1. Compatibility release. The wrapper exports
#      ONEDRIVE_NOTIFICATION_ICON="$FLATPAK_ID" (Flatpak already exports the
#      app-id icon to the host) and stops copying. Instead it deletes
#      ~/.local/share/icons/hicolor/scalable/apps/onedrive-notifications.svg
#      (or under $HOST_XDG_DATA_HOME), only when the file is byte-identical to
#      the icon kept below, so an icon the user put there is never touched,
#      and touches the theme directory. Keep extracting the icon here and keep
#      --filesystem=xdg-data/icons/hicolor:create in the manifest for that
#      comparison and deletion. Remove the seeded-config entry in flatpark.yml
#      and the icon line in the metainfo, which no longer describe what the
#      app does.
#   2. One release later, drop the cleanup from the wrapper, this extraction,
#      the hicolor:create permission and these comments.
icon=usr/share/icons/hicolor/scalable/apps/onedrive-notifications.svg
if bsdtar --no-same-owner -xf "$data" -C deb-unpack "./$icon" 2>/dev/null \
        && [ -s "deb-unpack/$icon" ]; then
    mkdir -p onedrive/share/icons/hicolor/scalable/apps
    cp "deb-unpack/$icon" onedrive/share/icons/hicolor/scalable/apps/
    chmod 644 onedrive/share/icons/hicolor/scalable/apps/onedrive-notifications.svg
else
    echo "onedrive.deb has no $icon; notifications will show no icon" >&2
fi

rm -rf deb-unpack appimage-tools onedrivegui.AppImage onedrive.deb appimage-tools.tar.xz
