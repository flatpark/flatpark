#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"

[ -f isocast.tar.gz ] || { echo "missing extra-data: isocast.tar.gz" >&2; exit 1; }
rm -rf stage bin
mkdir -p stage bin
# Flatpak runs this offline and may run it as root with no capabilities.
bsdtar --no-same-owner --strip-components=1 -xf isocast.tar.gz -C stage
# The app starts its engine and helpers from its own directory, and names the
# install.sh beside it as the command that downloads OpenH264.
for tool in isocast isocastd isocast-ui isocast-media isocast-browser isocast-vst2 install.sh; do
  [ -x "stage/$tool" ] || { echo "$tool missing from the tarball" >&2; exit 1; }
  mv "stage/$tool" bin/
done
rm -rf stage isocast.tar.gz
