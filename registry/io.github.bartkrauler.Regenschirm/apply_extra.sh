#!/bin/sh
# Runs at install time in /app/extra, offline.
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f regenschirm.tar.gz ] || { echo "missing extra-data: regenschirm.tar.gz" >&2; exit 1; }
rm -rf stage regenschirm && mkdir stage
bsdtar --no-same-owner -xf regenschirm.tar.gz -C stage
[ -x stage/regenschirm/bin/regenschirm ] || { echo "stage/regenschirm/bin/regenschirm is not in the archive" >&2; exit 1; }
mv stage/regenschirm regenschirm
rm -rf stage regenschirm.tar.gz
