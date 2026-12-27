#!/bin/sh
set -eu
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f noura.deb ] || { echo 'missing noura.deb' >&2; exit 1; }
rm -rf stage usr
mkdir stage
bsdtar -xOf noura.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/noura ] && [ -d stage/usr/lib/noura/plugins ] || { echo 'missing Noura payload' >&2; exit 1; }
mv stage/usr usr
rm -rf stage noura.deb
