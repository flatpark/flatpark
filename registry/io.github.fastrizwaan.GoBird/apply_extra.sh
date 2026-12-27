#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f gobird.tar.xz ] || { echo 'Missing extra-data: gobird.tar.xz' >&2; exit 1; }
rm -rf gobird
# Flatpak system installs run this as root without chown capabilities.
tar --no-same-owner -xJf gobird.tar.xz
[ -x gobird/bin/gobird ] && [ -x gobird/libexec/ladybird-hub ] && [ -d gobird/lib ] \
    || { echo 'GoBird or its engine is missing from the tarball' >&2; exit 1; }
rm gobird.tar.xz
