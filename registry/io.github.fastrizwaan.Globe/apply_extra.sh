#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f globe.tar.xz ] || { echo 'Missing extra-data: globe.tar.xz' >&2; exit 1; }
rm -rf globe
# Flatpak system installs run this as root without chown capabilities.
tar --no-same-owner -xJf globe.tar.xz
[ -x globe/bin/globe ] && [ -x globe/libexec/ladybird-hub ] && [ -d globe/lib ] \
    || { echo 'Globe or its engine is missing from the tarball' >&2; exit 1; }
rm globe.tar.xz
