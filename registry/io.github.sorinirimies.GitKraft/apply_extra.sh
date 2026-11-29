#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f gitkraft.tar.gz ] || { echo 'missing gitkraft.tar.gz' >&2; exit 1; }
rm -rf stage gitkraft
mkdir stage
bsdtar --no-same-owner -xf gitkraft.tar.gz -C stage
[ -x stage/gitkraft ] || { echo 'GitKraft binary missing' >&2; exit 1; }
mv stage/gitkraft gitkraft
rm -rf stage gitkraft.tar.gz
