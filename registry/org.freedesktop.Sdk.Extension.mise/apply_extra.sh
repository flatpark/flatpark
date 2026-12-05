#!/bin/sh
set -eu

tar -xJf mise.tar.xz --strip-components=1 --no-same-owner --no-same-permissions \
    -- mise/bin/mise mise/LICENSE
if [ ! -f bin/mise ] || [ -L bin/mise ] || [ ! -x bin/mise ]; then
    echo "Expected a standalone mise executable in the upstream archive" >&2
    exit 1
fi
rm mise.tar.xz
