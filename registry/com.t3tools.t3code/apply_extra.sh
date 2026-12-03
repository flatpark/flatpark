#!/bin/sh
set -eu
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f t3code.deb ] || { echo 'missing t3code.deb' >&2; exit 1; }
mkdir -p stage
bsdtar -xOf t3code.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x 'stage/opt/T3 Code (Beta)/t3code' ] || { echo 'T3 Code executable missing' >&2; exit 1; }
mv 'stage/opt/T3 Code (Beta)' t3code
chmod -R a-s t3code
rm -rf stage t3code.deb
