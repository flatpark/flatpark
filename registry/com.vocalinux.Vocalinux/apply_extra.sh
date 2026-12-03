#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# Unpack the official AppImage offline and keep its AppDir intact.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
offset="$("$tools/appimage-offset" Vocalinux.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "invalid AppImage offset: $offset" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -no-xattrs -o "$offset" -d vocalinux Vocalinux.AppImage
test -x vocalinux/AppRun
test -x vocalinux/AppRun.wrapped
test -x vocalinux/usr/bin/python3

# These helpers fill the AppImage's normal CLI dependencies inside the sandbox.
# Extract each Debian archive separately so a failure in either tar is fatal.
mkdir helpers
for package in libxdo3 xdotool xsel wl-clipboard; do
    bsdtar -xOf "$package.deb" 'data.tar*' > helper-data.tar
    bsdtar --no-same-owner -xf helper-data.tar -C helpers
done
for helper in xdotool xsel wl-copy wl-paste; do
    test -x "helpers/usr/bin/$helper"
done
test -f "helpers/usr/lib/$(uname -m)-linux-gnu/libxdo.so.3"

rm -rf appimage-tools appimage-tools.tar.xz Vocalinux.AppImage helper-data.tar \
    libxdo3.deb xdotool.deb xsel.deb wl-clipboard.deb
