#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
for f in betterspice.AppImage appimage-tools.tar.xz; do
  [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
bsdtar --no-same-owner -xf appimage-tools.tar.xz
offset="$(appimage-tools/bin/appimage-offset betterspice.AppImage)"
case "$offset" in ''|*[!0-9]*) echo "invalid AppImage offset: $offset" >&2; exit 1;; esac
appimage-tools/bin/unsquashfs -q -no-xattrs -d betterspice -o "$offset" betterspice.AppImage >/dev/null
[ -x betterspice/AppRun ] && [ -x betterspice/usr/bin/betterspice ] || { echo "missing AppImage launcher" >&2; exit 1; }
rm -rf appimage-tools appimage-tools.tar.xz betterspice.AppImage
