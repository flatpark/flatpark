#!/bin/sh
set -eu

# Runs offline at install time. Upstream's release is one platform-independent
# zip of a static web app (HTML, ES modules, WebAssembly) plus launchers for each
# OS; it is unpacked whole and unchanged to /app/extra/ebcrypto, where the
# package's own GTK/WebKitGTK launcher serves it. The upstream launchers in it
# (bin/launcher-linux and friends) are not used.

cd "${EXTRA_ROOT:-/app/extra}"
[ -f ebcrypto.zip ] || { echo "missing extra-data: ebcrypto.zip" >&2; exit 1; }

rm -rf stage ebcrypto
mkdir stage
# --no-same-owner: a system-wide apply_extra runs as root with every
# capability dropped and cannot restore archive ownership.
bsdtar --no-same-owner -xf ebcrypto.zip -C stage

# The app may arrive at the top of the zip or inside one directory; find the
# directory that holds index.html and src/main.js, and fail if it is ambiguous.
root=""
for d in stage stage/*/; do
    d="${d%/}"
    if [ -f "$d/index.html" ] && [ -f "$d/src/main.js" ]; then
        [ -z "$root" ] || { echo "more than one app root in the zip" >&2; exit 1; }
        root="$d"
    fi
done
[ -n "$root" ] || { echo "index.html and src/main.js not found in the EBCrypto zip" >&2; exit 1; }

mv "$root" ebcrypto
rm -rf stage ebcrypto.zip
