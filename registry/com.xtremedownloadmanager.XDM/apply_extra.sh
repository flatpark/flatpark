#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f xdm.tar.gz ] || { echo "missing xdm.tar.gz" >&2; exit 1; }
rm -rf stage xdm
mkdir stage
bsdtar --no-same-owner -xf xdm.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one directory" >&2; exit 1; }
mv "$1" xdm
[ -x xdm/bin/xdm-app ] && [ -f xdm/lib/app/xdm-app.cfg ] || { echo "incomplete XDM archive" >&2; exit 1; }
rm -rf stage xdm.tar.gz
