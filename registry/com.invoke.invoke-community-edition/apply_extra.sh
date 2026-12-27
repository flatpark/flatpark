#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
for file in invoke.AppImage appimage-tools.tar.xz; do
    [ -f "$file" ] || { echo "missing extra-data: $file" >&2; exit 1; }
done

rm -rf invoke appimage-tools
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
offset="$("$tools/appimage-offset" invoke.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "invalid AppImage offset: $offset" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d invoke -o "$offset" invoke.AppImage

# Take the executable name from electron-builder's AppRun so a rename is picked up on update.
launcher="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)"$|\1|p' invoke/AppRun)"
case "$launcher" in
    ''|[!a-zA-Z0-9]*|*[!a-zA-Z0-9._-]*) echo "invalid launcher name in AppRun" >&2; exit 1 ;;
esac
[ -f "invoke/$launcher" ] && [ -x "invoke/$launcher" ] && [ -f invoke/resources/app.asar ] \
    || { echo "incomplete Invoke AppDir" >&2; exit 1; }
printf '%s\n' "$launcher" > launcher

rm -rf invoke.AppImage appimage-tools.tar.xz appimage-tools
