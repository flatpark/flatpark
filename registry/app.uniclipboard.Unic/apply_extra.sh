#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
mkdir -p deb
bsdtar --no-same-owner -xf uniclipboard.deb -C deb
bsdtar --no-same-owner -xf deb/data.tar.* -C deb
mv deb/usr/lib/uniclipboard ./uniclipboard
test -x uniclipboard/unic-desktop
rm -rf deb uniclipboard.deb
