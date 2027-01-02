#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f prasa.tar.gz ] || { echo "Missing prasa.tar.gz" >&2; exit 1; }

# Only the standalone executable is needed here. Flatpak exports the desktop
# entry and icon from the manifest at build time.
rm -rf stage
mkdir stage
bsdtar --no-same-owner -xf prasa.tar.gz -C stage bin/prasa
[ -f stage/bin/prasa ] && [ -x stage/bin/prasa ] && [ ! -L stage/bin/prasa ] || {
    echo "Expected an executable bin/prasa in the upstream archive" >&2
    exit 1
}
mv -f stage/bin/prasa prasa
rmdir stage/bin stage
rm -f prasa.tar.gz
