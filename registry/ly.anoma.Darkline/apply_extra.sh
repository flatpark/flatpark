#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"

[ -f darkline.tar.gz ] || { echo "missing extra-data: darkline.tar.gz" >&2; exit 1; }
rm -rf stage bin
mkdir -p stage bin
# Flatpak runs this offline and may run it as root with no capabilities.
bsdtar --no-same-owner -xf darkline.tar.gz -C stage
for tool in darkline darkline-desktop; do
  [ -x "stage/$tool" ] || { echo "$tool missing from the tarball" >&2; exit 1; }
  mv "stage/$tool" bin/
done
rm -rf stage darkline.tar.gz
