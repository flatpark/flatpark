#!/bin/sh
set -eu

# Runs offline at install time. The release tarball is the app's /app tree (bin, share and, on x86_64, lib).
# It is unpacked whole into /app/extra: the binary finds libwebgpu_dawn.so in ../lib.
cd "${EXTRA_ROOT:-/app/extra}"

[ -f majestictab.tar.gz ] || { echo "missing extra-data: majestictab.tar.gz" >&2; exit 1; }
# --no-same-owner: a system-wide install runs this as root with no capabilities.
tar -xzf majestictab.tar.gz --no-same-owner
rm majestictab.tar.gz
[ -x bin/majestictab ] || { echo "bin/majestictab not found in the tarball" >&2; exit 1; }
