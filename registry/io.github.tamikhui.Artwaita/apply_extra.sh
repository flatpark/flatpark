#!/bin/sh
# Runs at install time in /app/extra, offline.
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
[ -f artwaita.tar.gz ] || { echo "missing extra-data: artwaita.tar.gz" >&2; exit 1; }
rm -rf artwaita
bsdtar --no-same-owner -xf artwaita.tar.gz
[ -x artwaita/bin/artwaita ] || { echo "artwaita/bin/artwaita is not in the archive" >&2; exit 1; }
rm artwaita.tar.gz
