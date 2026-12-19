#!/bin/sh
set -eu

# Runs offline at install time. The official .deb is the editor plus the
# GStreamer plugin that sits under usr/lib. The runtime has no ar or dpkg;
# bsdtar reads the deb. The binary looks beside that tree, so the usr
# layout stays intact.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f oficina-cam.deb ] || { echo "missing extra-data: oficina-cam.deb" >&2; exit 1; }
rm -rf stage usr
mkdir stage
bsdtar -xOf oficina-cam.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/oficina-cam ] || { echo "oficina-cam not found in the .deb" >&2; exit 1; }
mv stage/usr usr
rm -rf stage oficina-cam.deb
chmod +x usr/bin/oficina-cam
