#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f pomatez.deb ] || { echo "missing extra-data: pomatez.deb" >&2; exit 1; }
rm -rf stage app
mkdir stage
# System installs run as root without capabilities; do not restore ownership.
bsdtar -xOf pomatez.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/opt/Pomatez/pomatez ] || { echo "Pomatez launcher missing in .deb" >&2; exit 1; }
[ -f stage/opt/Pomatez/resources/app.asar ] || { echo "resources/app.asar missing in .deb" >&2; exit 1; }
mv stage/opt/Pomatez app
chmod -R a-s app
printf '%s\n' pomatez > launcher
rm -rf stage pomatez.deb
