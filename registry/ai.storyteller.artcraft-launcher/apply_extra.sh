#!/bin/sh
set -eu

# Runs offline at install time. The official archive is one directory
# with the two binaries.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f artcraft-launcher.tar.gz ] || { echo "missing extra-data: artcraft-launcher.tar.gz" >&2; exit 1; }
rm -rf stage artcraft-launcher
mkdir stage
tar --no-same-owner -xzf artcraft-launcher.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one directory in the archive" >&2; exit 1; }
mv "$1" artcraft-launcher
[ -x artcraft-launcher/bin/artcraft-launcher ] && [ -x artcraft-launcher/bin/craft-ai-mcp ] \
    || { echo "launcher binaries not found in the archive" >&2; exit 1; }
rm -rf stage artcraft-launcher.tar.gz
chmod +x artcraft-launcher/bin/artcraft-launcher artcraft-launcher/bin/craft-ai-mcp
