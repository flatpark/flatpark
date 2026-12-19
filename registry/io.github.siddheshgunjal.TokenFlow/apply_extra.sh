#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f tokenflow.deb ] || { echo 'missing tokenflow.deb' >&2; exit 1; }
mkdir stage
bsdtar -xOf tokenflow.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/tokenflow ] || { echo 'missing tokenflow binary' >&2; exit 1; }
mv stage/usr/bin/tokenflow tokenflow
ln -s tokenflow io.github.siddheshgunjal.TokenFlow
rm -rf stage tokenflow.deb
