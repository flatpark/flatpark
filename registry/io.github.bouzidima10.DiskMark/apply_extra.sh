#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
test -f diskmark.tar.gz
rm -rf stage
mkdir stage
bsdtar --no-same-owner -xf diskmark.tar.gz -C stage
test -x stage/diskmark/bin/diskmark
test -x stage/diskmark/bin/fio
test -f stage/diskmark/lib/libaio.so.1
rm -rf app
mv stage/diskmark app
rm -rf stage diskmark.tar.gz
