#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f haveno.deb ] || { echo 'missing haveno.deb' >&2; exit 1; }
mkdir stage
bsdtar -xOf haveno.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/opt/haveno/bin/Haveno ] && [ -f stage/opt/haveno/lib/app/Haveno.cfg ] || { echo 'Haveno launcher or configuration missing' >&2; exit 1; }
mv stage/opt/haveno haveno
rm -rf stage haveno.deb
