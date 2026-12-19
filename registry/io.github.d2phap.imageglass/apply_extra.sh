#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The tarball is
# upstream's portable Linux build: one ImageGlass/ directory holding the
# NativeAOT ImageGlass executable, its native libraries, and the _lang and
# _themes folders it reads from beside itself. It is staged whole, unmodified,
# at /app/extra/imageglass.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# build time; nothing Flatpak exports can come from the download.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f imageglass.tar.gz ] || { echo "missing extra-data: imageglass.tar.gz" >&2; exit 1; }

rm -rf stage imageglass
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and the archive records uid 1000, so restoring the
# owner would abort the unpack.
bsdtar --no-same-owner -xf imageglass.tar.gz -C stage

# Don't trust the top-level name; take the one directory there is.
top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ -n "$top" ] && [ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] \
  || { echo "expected one top-level directory in the tarball" >&2; exit 1; }
mv "$top" imageglass

[ -f imageglass/ImageGlass ] || { echo "ImageGlass executable not found in the tarball" >&2; exit 1; }
chmod 755 imageglass/ImageGlass
[ -f imageglass/libSkiaSharp.so ] || { echo "libSkiaSharp.so not found in the tarball" >&2; exit 1; }

rm -rf stage imageglass.tar.gz
