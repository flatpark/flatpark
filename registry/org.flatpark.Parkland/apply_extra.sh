#!/bin/sh
set -eu

# Runs offline at install time. The release asset is a single self-contained
# binary, downloaded as org.flatpark.Parkland on either arch; /app/bin links
# to it here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f org.flatpark.Parkland ] || { echo "missing extra-data: org.flatpark.Parkland" >&2; exit 1; }
chmod 755 org.flatpark.Parkland
