#!/bin/sh
set -eu

# Runs offline at install time. Upstream's portable release archive: the
# Python program, its data (gresource, GSettings schema, icons, translations),
# the pure-Python requests stack it uses, and a launcher that points them at
# each other. GTK 4, libadwaita, libsecret, GStreamer and Python come from the
# runtime. The vendor's files run unmodified.

cd "${EXTRA_ROOT:-/app/extra}"

[ -f actiongroovenc.tar.gz ] || { echo "missing extra-data: actiongroovenc.tar.gz" >&2; exit 1; }

# Runs again on every update in the same /app/extra: drop the old tree first.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and the archive records uid 1001.
rm -rf actiongroovenc
tar --no-same-owner -xzf actiongroovenc.tar.gz
[ -x actiongroovenc/actiongroovenc ] && [ -f actiongroovenc/usr/bin/actiongroovenc ] || {
    echo "launcher not found in the release archive" >&2; exit 1; }

rm -f actiongroovenc.tar.gz
