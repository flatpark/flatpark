#!/bin/sh
set -eu

# Runs offline at install time. The official archive is a directory of
# two binaries and the two libraries they look for beside themselves.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f greycard.tar.gz ] || { echo "missing extra-data: greycard.tar.gz" >&2; exit 1; }
rm -rf greycard
bsdtar --no-same-owner --no-xattrs -xf greycard.tar.gz
set -- greycard-*-linux
[ -d "$1" ] || { echo "greycard directory not found in the archive" >&2; exit 1; }
[ -x "$1/bin/greycard-ui" ] && [ -x "$1/bin/greycard" ] \
    || { echo "greycard binaries not found in the archive" >&2; exit 1; }
[ -f "$1/bin/libonnxruntime.so" ] && [ -f "$1/bin/libwebgpu_dawn.so" ] \
    || { echo "ONNX Runtime or Dawn not found beside the binaries" >&2; exit 1; }
mv "$1" greycard
rm -f greycard.tar.gz
chmod +x greycard/bin/greycard greycard/bin/greycard-ui
