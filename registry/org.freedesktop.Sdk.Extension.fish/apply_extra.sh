#!/bin/sh
set -eu

mkdir -p bin
tar -xJf fish.tar.xz --no-same-owner --no-same-permissions -C bin -- fish
if [ ! -f bin/fish ] || [ -L bin/fish ] || [ ! -x bin/fish ]; then
    echo "Expected a standalone fish executable in the upstream archive" >&2
    exit 1
fi
rm fish.tar.xz
