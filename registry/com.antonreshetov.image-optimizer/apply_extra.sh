#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# A Snap is a SquashFS image starting at byte zero. Keep the Electron
# executable, resources and bundled compressors in their original layout.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
./appimage-tools/bin/unsquashfs -quiet -no-progress -no-xattrs -d image-optimizer image-optimizer.snap
chmod 755 image-optimizer

if [ ! -x image-optimizer/image-optimizer ] || [ ! -f image-optimizer/resources/app.asar ]; then
    echo "Image Optimizer executable or app.asar missing from the Snap" >&2
    exit 1
fi

rm -rf image-optimizer.snap appimage-tools.tar.xz appimage-tools
