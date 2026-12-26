#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships the Linux x86_64 build as one
# standalone executable, so there is nothing to unpack: move it to the fixed
# path the wrapper starts.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f LovelyMiscLab-linux-x64 ] || {
  echo "missing extra-data: LovelyMiscLab-linux-x64" >&2
  exit 1
}

mv -f LovelyMiscLab-linux-x64 LovelyMiscLab
chmod 755 LovelyMiscLab
