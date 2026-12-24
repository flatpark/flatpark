#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
for file in offline-translator.AppImage appimage-tools.tar.xz; do
    [ -f "$file" ] || { echo "missing extra-data: $file" >&2; exit 1; }
done

rm -rf app appimage-tools
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
offset="$("$tools/appimage-offset" offline-translator.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "invalid AppImage SquashFS offset: $offset" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d app -o "$offset" offline-translator.AppImage

[ -x app/AppRun ] && [ -x app/usr/bin/offline-translator-linux ] || {
    echo "Offline Translator entry point missing from AppImage" >&2
    exit 1
}
rm -rf appimage-tools offline-translator.AppImage appimage-tools.tar.xz
