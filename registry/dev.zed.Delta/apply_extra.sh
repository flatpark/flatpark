#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f delta.tar.gz ] || { echo 'missing delta.tar.gz' >&2; exit 1; }
mkdir -p stage
bsdtar --no-same-owner -xf delta.tar.gz -C stage
[ -x stage/Delta/bin/delta ] && [ -x stage/Delta/bin/delta-app ] || { echo 'missing Delta executables' >&2; exit 1; }
mv stage/Delta delta
rmdir stage
rm delta.tar.gz
