#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"

[ -f hex.deb ] || { echo "missing extra-data: hex.deb" >&2; exit 1; }
rm -rf stage bin
mkdir -p stage bin
# Flatpak runs this offline and may run it as root with no capabilities.
bsdtar -xOf hex.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/hex ] || { echo "Hex executable missing from .deb" >&2; exit 1; }
mv stage/usr/bin/hex bin/
rm -rf stage hex.deb

# Wayland clipboard and typing helpers, from Debian.
for pkg in wl-clipboard wtype; do
  [ -f "$pkg.deb" ] || { echo "missing extra-data: $pkg.deb" >&2; exit 1; }
  mkdir -p stage
  bsdtar -xOf "$pkg.deb" 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
  rm -f "$pkg.deb"
done
for tool in wl-copy wl-paste wtype; do
  [ -x "stage/usr/bin/$tool" ] || { echo "$tool missing from its .deb" >&2; exit 1; }
  mv "stage/usr/bin/$tool" bin/
done
rm -rf stage
