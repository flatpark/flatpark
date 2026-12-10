#!/bin/sh
set -eu

# Runs offline at install time inside org.kde.Platform. The archive is the /app
# tree of Depot's own Flatpak build on the same runtime: bin/depot, with its QML
# compiled in, and the licence. It is unpacked as is.

cd "${EXTRA_ROOT:-/app/extra}"

[ -f depot.tar.gz ] || { echo "missing extra-data: depot.tar.gz" >&2; exit 1; }

rm -rf depot
mkdir depot
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf depot.tar.gz -C depot

[ -x depot/bin/depot ] || { echo "bin/depot not found in the archive" >&2; exit 1; }

rm -f depot.tar.gz
