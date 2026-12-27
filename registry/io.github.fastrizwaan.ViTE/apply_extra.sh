#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f vite.tar.gz ] || { echo 'Missing extra-data: vite.tar.gz' >&2; exit 1; }
rm -rf vite
# Flatpak system installs run this as root without chown capabilities.
tar --no-same-owner -xzf vite.tar.gz
[ -x vite/bin/vite ] && [ -d vite/share/vite/themes ] && [ -d vite/lib ] \
    || { echo 'ViTE program or data missing from the tarball' >&2; exit 1; }
rm vite.tar.gz
