#!/bin/sh
set -eu

# Runs offline at install time. The official archive is the one binary.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f burncraft.tar.gz ] || { echo "missing extra-data: burncraft.tar.gz" >&2; exit 1; }
rm -rf stage burncraft
mkdir stage
tar --no-same-owner -xzf burncraft.tar.gz -C stage
[ -f stage/burncraft ] || { echo "burncraft binary not found in the archive" >&2; exit 1; }
mv stage/burncraft burncraft
rm -rf stage burncraft.tar.gz
chmod +x burncraft
