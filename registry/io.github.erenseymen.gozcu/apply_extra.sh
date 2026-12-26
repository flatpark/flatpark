#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The release tarball
# has one versioned top directory; it is moved to a fixed path that the links
# in /app/bin and /app/libexec point to.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f gozcu.tar.gz ] || { echo "missing extra-data: gozcu.tar.gz" >&2; exit 1; }

rm -rf stage gozcu
mkdir stage
# --no-same-owner: a system-wide install runs this as root without capabilities.
bsdtar --no-same-owner -xf gozcu.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one top-level directory" >&2; exit 1; }
for f in bin/gozcu libexec/gozcu-host; do
  [ -x "$top/$f" ] || { echo "$f not found in the tarball" >&2; exit 1; }
done
mv "$top" gozcu

rm -rf stage gozcu.tar.gz
