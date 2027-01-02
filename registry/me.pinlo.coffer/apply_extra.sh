#!/bin/sh
set -eu
(set -o pipefail) 2>/dev/null && set -o pipefail || true

# Runs offline at install time. Unpacks Coffer from its release .deb (Python,
# architecture independent) and the official restic binary.
cd "${EXTRA_ROOT:-/app/extra}"

[ -f coffer.deb ] || { echo "missing extra-data: coffer.deb" >&2; exit 1; }
[ -f restic.bz2 ] || { echo "missing extra-data: restic.bz2" >&2; exit 1; }

rm -rf stage usr
mkdir stage
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf coffer.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -f stage/usr/share/coffer/coffer/__main__.py ] || { echo "coffer not found in .deb" >&2; exit 1; }
mv stage/usr usr

bunzip2 -c restic.bz2 > restic
chmod 755 restic
rm -rf stage coffer.deb restic.bz2
