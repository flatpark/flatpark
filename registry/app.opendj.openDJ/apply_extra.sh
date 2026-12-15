#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f opendj.tar.gz ] || { echo 'missing opendj.tar.gz' >&2; exit 1; }
rm -rf stage opendj
mkdir stage
bsdtar --no-same-owner -xf opendj.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] && [ -x "$1/bin/opendj" ] || { echo 'unexpected OpenDJ archive layout' >&2; exit 1; }
mv "$1" opendj
rm -rf stage opendj.tar.gz
