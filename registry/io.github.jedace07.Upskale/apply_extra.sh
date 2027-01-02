#!/bin/sh
set -eu

# Runs offline at install time inside org.kde.Platform. The archive is the /app
# tree of Upskale's own Flatpak build on the same runtime: bin/upskale,
# bin/upskale-worker, the bundled Real-ESRGAN model and the licences.

cd "${EXTRA_ROOT:-/app/extra}"

[ -f upskale.tar.gz ] || { echo "missing extra-data: upskale.tar.gz" >&2; exit 1; }

rm -rf upskale
mkdir upskale
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf upskale.tar.gz -C upskale

[ -x upskale/bin/upskale ] || { echo "bin/upskale not found in the archive" >&2; exit 1; }
[ -x upskale/bin/upskale-worker ] || { echo "bin/upskale-worker not found in the archive" >&2; exit 1; }

rm -f upskale.tar.gz
