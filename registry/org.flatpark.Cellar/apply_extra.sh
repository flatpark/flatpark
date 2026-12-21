#!/bin/sh
set -eu

# Runs offline at install time. The release asset is a single self-contained
# binary (GUI and CLI in one, 7-Zip and cabextract inside); stage it under the
# name /app/bin/cellar links to.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f cellar-x86_64 ] || { echo "missing extra-data: cellar-x86_64" >&2; exit 1; }
mv cellar-x86_64 cellar
chmod +x cellar
