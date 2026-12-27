#!/bin/sh
set -eu

# Runs offline at install time. The upstream Linux archive holds one directory
# with the GPUI executable and its README, desktop entry and icon. The package
# ships its own desktop entry, icon and metainfo at build time, so only the
# executable is kept at the fixed path the wrapper starts.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f lovelycat-linux-x86_64.tar.gz ] || {
  echo "missing extra-data: lovelycat-linux-x86_64.tar.gz" >&2
  exit 1
}

rm -rf stage lovelycat
mkdir stage
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's uid/gid fails.
bsdtar --no-same-owner -xf lovelycat-linux-x86_64.tar.gz -C stage

[ -f stage/lovelycat-linux-x86_64/lovelycat ] || {
  echo "lovelycat binary not found in the archive" >&2
  exit 1
}

mv stage/lovelycat-linux-x86_64/lovelycat lovelycat
rm -rf stage lovelycat-linux-x86_64.tar.gz
chmod 755 lovelycat
