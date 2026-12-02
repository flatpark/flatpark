#!/bin/sh
set -eu

# Runs offline at install time. The official archive is one directory
# with the binary.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f cnccraft.tar.gz ] || { echo "missing extra-data: cnccraft.tar.gz" >&2; exit 1; }
rm -rf stage cnccraft
mkdir stage
tar --no-same-owner -xzf cnccraft.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] && [ -f "$1/cnccraft" ] || { echo "cnccraft binary not found in the archive" >&2; exit 1; }
mv "$1" cnccraft
rm -rf stage cnccraft.tar.gz
chmod +x cnccraft/cnccraft
