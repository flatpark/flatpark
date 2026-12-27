#!/bin/sh
set -eu

# Runs offline at install and update time, in /app/extra. The tarball is Ichigo's own release
# asset: one top folder, ichigo/, that runs from wherever it is.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
archive=ichigo-linux-x86_64.tar.zst

[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }
rm -rf ichigo
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar --no-same-owner -xf "$archive"
[ -x ichigo/bin/ichigo ] || { echo "ichigo/bin/ichigo not found in $archive" >&2; exit 1; }
[ -f ichigo/share/ichigo/ichigo.gresource ] || { echo "ichigo.gresource not found in $archive" >&2; exit 1; }
rm -f "$archive"
