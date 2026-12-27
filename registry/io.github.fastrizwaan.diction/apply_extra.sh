#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f diction.tar.gz ] || { echo 'Missing extra-data: diction.tar.gz' >&2; exit 1; }
rm -rf diction
# Flatpak system installs run this as root without chown capabilities.
tar --no-same-owner -xzf diction.tar.gz
[ -x diction/bin/diction ] && [ -x diction/bin/diction-search-provider ] \
    && [ -d diction/share/diction/themes ] && [ -d diction/share/diction/dictionaries ] \
    || { echo 'Diction program or data missing from the tarball' >&2; exit 1; }
rm diction.tar.gz
