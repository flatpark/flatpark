#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's only
# Linux downloads are electron-builder AppImages (one per arch, plus "legacy"
# Electron 22 builds that are not used), so this unpacks the AppImage. Nothing
# in the tree is changed.
#
# A type-2 AppImage is an ELF stub with a SquashFS image appended. It is never
# executed or FUSE-mounted; the appimage-tools extra-data supplies
#   appimage-offset  prints the byte offset where the SquashFS begins
#   unsquashfs       unpacks from that offset
# and the AppDir is staged whole at /app/extra/yakit.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in yakit.AppImage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf yakit squashfs-root appimage-tools launcher

# --no-same-owner: a system-wide apply_extra runs as root with every capability
# dropped and cannot restore archive ownership. -no-xattrs keeps unsquashfs from
# trying to set xattrs the sandbox does not allow.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
if [ ! -x "$tools/appimage-offset" ] || [ ! -x "$tools/unsquashfs" ]; then
    echo "appimage-tools stack incomplete" >&2; exit 1
fi

offset="$("$tools/appimage-offset" yakit.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -o "$offset" -d squashfs-root yakit.AppImage >/dev/null

# electron-builder names the launcher after executableName, which upstream can
# change; read it from the AppDir's AppRun rather than writing it here:
#   BIN="$APPDIR/yakit"
[ -f squashfs-root/AppRun ] || { echo "AppRun missing from the AppDir" >&2; exit 1; }
name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' squashfs-root/AppRun | head -n1)"
[ -n "$name" ] || { echo "could not read the launcher name from the AppDir's AppRun" >&2; exit 1; }
[ -x "squashfs-root/$name" ] || { echo "launcher '$name' from AppRun not executable in the AppDir" >&2; exit 1; }
[ -f squashfs-root/resources/app.asar ] || { echo "resources/app.asar missing in the AppDir" >&2; exit 1; }
# The yak engine Yakit installs into its data folder on first start ships
# inside the AppDir as bins/yak.zip; fail here rather than at first launch if
# upstream moves it.
[ -f squashfs-root/bins/yak.zip ] || { echo "bins/yak.zip (bundled yak engine) missing in the AppDir" >&2; exit 1; }

# chrome-sandbox is setuid root in some electron-builder trees; it is unused
# under zypak and Flatpak refuses setuid files.
chmod -R a-s squashfs-root

mv squashfs-root yakit
# Recorded beside the app tree, not inside it, so the vendor's tree stays as
# shipped.
printf '%s\n' "$name" > launcher

# Drop the ~215 MiB AppImage and the extractor now that the tree is staged.
rm -rf yakit.AppImage appimage-tools.tar.xz appimage-tools
