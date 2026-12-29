#!/bin/sh
set -eu

# Runs offline at install time. The official archive is a directory of
# two binaries and the libraries they look for beside themselves.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f greycard.tar.gz ] || { echo "missing extra-data: greycard.tar.gz" >&2; exit 1; }
rm -rf greycard
bsdtar --no-same-owner --no-xattrs -xf greycard.tar.gz
set -- greycard-*-linux
[ -d "$1" ] || { echo "greycard directory not found in the archive" >&2; exit 1; }
[ -x "$1/bin/greycard-ui" ] && [ -x "$1/bin/greycard" ] \
    || { echo "greycard binaries not found in the archive" >&2; exit 1; }
[ -f "$1/bin/libonnxruntime.so" ] \
    || { echo "ONNX Runtime not found beside the binaries" >&2; exit 1; }
# Only the x86_64 build draws through Dawn; aarch64 links wgpu in.
if [ "$(uname -m)" = x86_64 ]; then
    [ -f "$1/bin/libwebgpu_dawn.so" ] \
        || { echo "Dawn not found beside the binaries" >&2; exit 1; }
fi
mv "$1" greycard
rm -f greycard.tar.gz
chmod +x greycard/bin/greycard greycard/bin/greycard-ui
