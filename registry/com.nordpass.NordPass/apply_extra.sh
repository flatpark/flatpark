#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# Keep the Electron bundle together and use the Flatpak runtime's system
# libraries. The Snap launcher and its compatibility libraries stay out.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
./appimage-tools/bin/unsquashfs -quiet -no-progress -no-xattrs -d nordpass nordpass.snap \
    nordpass chrome_crashpad_handler '*.dat' '*.bin' '*.so*' '*.json' '*.pak' \
    locales resources
chmod 755 nordpass

if [ ! -x nordpass/nordpass ] || [ ! -f nordpass/resources/app.asar ]; then
    echo "NordPass executable or app.asar missing from the Snap" >&2
    exit 1
fi

rm -rf nordpass.snap appimage-tools.tar.xz appimage-tools
