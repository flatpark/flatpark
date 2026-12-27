#!/bin/sh
# Runs at install time in the extension's extra/ folder, after Flatpak has
# downloaded upstream's standalone release and checked its sha256. The
# archive holds a single static fish, with its functions and completions
# built in; bin/fish of the extension links to extra/bin/fish.
set -eu
mkdir -p bin
tar -xJf fish.tar.xz --no-same-owner --no-same-permissions -C bin -- fish
rm -f fish.tar.xz
if [ ! -f bin/fish ] || [ -L bin/fish ] || [ ! -x bin/fish ]; then
    echo "Expected a standalone fish executable in the upstream archive" >&2
    exit 1
fi
