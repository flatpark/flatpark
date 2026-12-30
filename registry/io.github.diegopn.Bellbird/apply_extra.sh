#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
test -f bellbird.deb
rm -rf stage app
mkdir stage
bsdtar -xOf bellbird.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
test -x stage/usr/bin/bellbird
mv stage/usr app
rm -rf stage bellbird.deb
