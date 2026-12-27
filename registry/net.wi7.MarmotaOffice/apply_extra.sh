#!/bin/sh
set -eu

# Runs offline at install time: unpacks the published release, unchanged, to a path without a version.
cd "${EXTRA_ROOT:-/app/extra}"
rm -rf marmota-office
mkdir marmota-office
# --no-same-owner: a system-wide install runs this as root without the right to change owners
tar --no-same-owner --strip-components=1 -C marmota-office -xzf marmota-office.tar.gz
[ -x marmota-office/marmota ] || { echo "marmota not found in the archive" >&2; exit 1; }
rm -f marmota-office.tar.gz
