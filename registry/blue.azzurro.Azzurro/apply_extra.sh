#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f azzurro.tar.gz ] || { echo "missing extra-data: azzurro.tar.gz" >&2; exit 1; }

rm -rf azzurro
mkdir -p azzurro
# A system-wide install runs apply_extra as root with capabilities dropped.
bsdtar --no-same-owner --strip-components=1 -xzf azzurro.tar.gz -C azzurro

[ -x azzurro/bin/azzurro ] || { echo "azzurro/bin/azzurro missing after unpack" >&2; exit 1; }

rm -f azzurro.tar.gz
