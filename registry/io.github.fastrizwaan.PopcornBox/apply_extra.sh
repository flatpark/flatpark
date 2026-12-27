#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f popcornbox.tar.gz ] || { echo 'Missing extra-data: popcornbox.tar.gz' >&2; exit 1; }
rm -rf popcornbox
# Flatpak system installs run this as root without chown capabilities.
tar --no-same-owner -xzf popcornbox.tar.gz
[ -f popcornbox/bin/popcornbox ] && [ -d popcornbox/share/popcorn-box ] && [ -d popcornbox/lib ] \
    || { echo 'PopcornBox launcher or data missing from the tarball' >&2; exit 1; }
rm popcornbox.tar.gz
