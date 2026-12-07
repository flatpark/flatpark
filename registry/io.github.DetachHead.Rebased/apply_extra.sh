#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f rebased.tar.gz ] || { echo "missing rebased.tar.gz" >&2; exit 1; }
rm -rf stage rebased
mkdir stage
bsdtar --no-same-owner -xf rebased.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one application directory" >&2; exit 1; }
mv "$1" rebased
[ -x rebased/bin/rebased ] && [ -x rebased/jbr/bin/java ] || { echo "missing launcher or bundled Java" >&2; exit 1; }
rm -rf stage rebased.tar.gz
