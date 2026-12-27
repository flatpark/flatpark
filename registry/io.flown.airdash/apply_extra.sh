#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# The Snap is a SquashFS at offset zero. Keep the Flutter bundle layout and
# extract only the executable, libraries and assets.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
./appimage-tools/bin/unsquashfs -quiet -no-progress -no-xattrs -d airdash airdash.snap airdash lib data
chmod 755 airdash

if [ ! -x airdash/airdash ] || [ ! -f airdash/lib/libapp.so ] \
    || [ ! -f airdash/lib/libwebrtc.so ] || [ ! -d airdash/data/flutter_assets ]; then
    echo "AirDash executable, libraries or assets missing from the Snap" >&2
    exit 1
fi

rm -rf airdash.snap appimage-tools.tar.xz appimage-tools
