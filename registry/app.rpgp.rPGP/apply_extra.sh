#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f rpgp.tar.gz ] || { echo "missing extra-data: rpgp.tar.gz" >&2; exit 1; }

rm -rf rpgp
mkdir -p rpgp
# A system-wide install runs apply_extra as root with capabilities dropped.
bsdtar --no-same-owner --strip-components=1 -xzf rpgp.tar.gz -C rpgp

[ -x rpgp/bin/rpgp ] || { echo "rpgp/bin/rpgp missing after unpack" >&2; exit 1; }

rm -f rpgp.tar.gz
