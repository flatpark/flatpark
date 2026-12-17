#!/bin/sh
set -eu

# Runs offline at install time: unpacks the /app tree the app's release CI
# exports into /app/extra. Nothing from it is executed here.
[ -f gnome-extensions-store.tar.gz ] || { echo "missing extra-data: gnome-extensions-store.tar.gz" >&2; exit 1; }

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf gnome-extensions-store.tar.gz

[ -d share/gnome-extensions-store/extstore ]  || { echo "extstore missing after unpack" >&2; exit 1; }
[ -x bin/git ]                                || { echo "bin/git missing after unpack" >&2; exit 1; }
[ -f share/glib-2.0/schemas/gschemas.compiled ] || { echo "schemas missing after unpack" >&2; exit 1; }

rm -f gnome-extensions-store.tar.gz
