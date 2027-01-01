#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's
# official Linux build is a .tar.gz with one top directory (InventCraft/)
# holding the launcher, its _internal/ tree and install.sh. The bytes are
# unpacked unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=inventcraft.tar.gz
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

rm -rf inventcraft stage
mkdir stage
# --no-same-owner: the tarball records a non-root owner (runner), and on a
# system-wide install Flatpak runs apply_extra as root with every capability
# dropped, so restoring that owner fails and aborts the unpack.
bsdtar --no-same-owner -xf "$archive" -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one top-level directory" >&2; exit 1; }
[ -x "$top/InventCraft" ] || { echo "InventCraft launcher not found in the tarball" >&2; exit 1; }
[ -d "$top/_internal" ] || { echo "_internal directory missing after unpack" >&2; exit 1; }
mv "$top" inventcraft

rm -rf stage "$archive"
