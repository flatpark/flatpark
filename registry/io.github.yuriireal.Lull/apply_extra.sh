#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream publishes a
# prebuilt tarball containing bin/lull and share/glib-2.0/schemas/gschemas.compiled.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=lull-linux-x86_64.tar.gz
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

tar --no-same-owner -xzf "$archive"
[ -x "bin/lull" ] || { echo "bin/lull not found in tarball" >&2; exit 1; }
[ -f "share/glib-2.0/schemas/gschemas.compiled" ] || { echo "gschemas.compiled not found in tarball" >&2; exit 1; }

rm -f "$archive"
