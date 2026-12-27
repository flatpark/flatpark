#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream's .deb is a plain tree: one Rust binary in
# usr/bin/pm-light, with its desktop entry, icons and license. Only the binary is kept, at the path the wrapper starts;
# the desktop entry, icon and metainfo come with the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f pm-light.deb ] || { echo "missing extra-data: pm-light.deb" >&2; exit 1; }

rm -rf stage pm-light
mkdir stage
# The runtime has no ar or dpkg; bsdtar reads the .deb's ar container. --no-same-owner: a system-wide install runs
# this as root with no capabilities.
bsdtar -xOf pm-light.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -f stage/usr/bin/pm-light ] || { echo "pm-light not found in .deb" >&2; exit 1; }
mv stage/usr/bin/pm-light pm-light
rm -rf stage pm-light.deb
chmod +x pm-light
