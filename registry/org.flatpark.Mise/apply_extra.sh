#!/bin/sh
# Runs at install time in the extension's extra/ folder, after Flatpak has
# downloaded upstream's static (musl) release and checked its sha256. Keeps
# the binary, as bin/origin-mise-bin, and its licence; bin/mise of the
# extension, a wrapper, runs it. Why the binary is not named mise: the end of
# mise-wrapper.sh.
set -eu
tar -xJf mise.tar.xz --strip-components=1 --no-same-owner --no-same-permissions \
    -- mise/bin/mise mise/LICENSE
rm -f mise.tar.xz
if [ ! -f bin/mise ] || [ -L bin/mise ] || [ ! -x bin/mise ]; then
    echo "Expected a standalone mise executable in the upstream archive" >&2
    exit 1
fi
mv bin/mise bin/origin-mise-bin
