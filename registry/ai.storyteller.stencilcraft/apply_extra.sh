#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f stencilcraft.tar.gz ] || { echo "missing archive" >&2; exit 1; }
rm -rf stage stencilcraft
mkdir stage
tar --no-same-owner -xzf stencilcraft.tar.gz -C stage
set -- stage/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one directory" >&2; exit 1; }
mv "$1" stencilcraft
for b in stencilcraft stencilcraft-cli; do
  [ -x "stencilcraft/bin/$b" ] || { echo "missing $b" >&2; exit 1; }
done
rm -rf stage stencilcraft.tar.gz
