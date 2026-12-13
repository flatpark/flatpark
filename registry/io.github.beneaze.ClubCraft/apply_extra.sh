#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships one tarball whose top directory
# is ClubCraft/ with the binary and icon. Unpack and rename it to a stable path
# the wrapper execs.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f clubcraft.tar.gz ] || { echo "missing extra-data: clubcraft.tar.gz" >&2; exit 1; }

tar --no-same-owner -xzf clubcraft.tar.gz
[ -d ClubCraft ] || { echo "ClubCraft dir not found in tarball" >&2; exit 1; }
rm -rf clubcraft
mv ClubCraft clubcraft
[ -x clubcraft/ClubCraft ] || { echo "ClubCraft binary not found" >&2; exit 1; }

rm -f clubcraft.tar.gz