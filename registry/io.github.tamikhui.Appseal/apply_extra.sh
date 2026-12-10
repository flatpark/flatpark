#!/bin/sh
# Unpacks the Appseal release archive into /app/extra/appseal.
# Runs at install time, offline, inside the runtime.
set -eu

cd /app/extra

[ -f appseal.tar.gz ] || { echo "appseal.tar.gz was not downloaded" >&2; exit 1; }

# --no-same-owner: a system-wide install runs this as root without
# capabilities, so restoring the archive's owner would fail.
bsdtar --no-same-owner -xf appseal.tar.gz

# The archive holds one fixed folder, appseal/ (bin/ and share/). Fail here,
# rather than ship an app that cannot start, if a release changes that layout.
[ -x appseal/bin/appseal ] || { echo "appseal/bin/appseal is missing or not executable" >&2; exit 1; }
[ -f appseal/share/appseal/window.py ] || { echo "appseal/share/appseal/window.py is missing" >&2; exit 1; }

rm -f appseal.tar.gz
