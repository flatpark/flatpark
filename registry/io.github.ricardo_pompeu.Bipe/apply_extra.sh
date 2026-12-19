#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
mkdir -p stage
tar --no-same-owner -xzf bipe.tar.gz -C stage bin/bipe share/bipe
test -x stage/bin/bipe
test -s stage/share/bipe/bipe/ui.py
rm -rf payload
mv stage payload
rm bipe.tar.gz
