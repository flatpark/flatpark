#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Keep the .deb's
# usr tree at fieldcraft/ so both launchers and the bundled licenses retain
# their relative paths.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=fieldcraft.deb
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

# The runtime's bsdtar reads both the Debian container and its data archive.
# A system-wide install runs as root with no capabilities to restore owners.
rm -rf stage
mkdir stage
bsdtar -xOf "$archive" 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

for b in fieldcraft fieldcraft-cli; do
  [ -x "stage/usr/bin/$b" ] || { echo "usr/bin/$b not found in $archive" >&2; exit 1; }
done

rm -rf fieldcraft
mv stage/usr fieldcraft
rm -rf stage "$archive"
