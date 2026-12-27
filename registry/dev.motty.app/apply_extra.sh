#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The tarball is
# upstream's portable Linux build: one versioned top directory holding the
# single `motty` executable, its desktop entry, icon and an install.sh we
# don't use. Rename the directory to a stable path for the wrapper.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f motty.tar.gz ] || { echo "missing extra-data: motty.tar.gz" >&2; exit 1; }

rm -rf stage motty
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf motty.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d -name 'motty-*-linux-*')"
[ -n "$top" ] && [ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || {
  echo "expected one motty-*-linux-* directory in the tarball" >&2; exit 1; }
mv "$top" motty
[ -f motty/motty ] && [ -x motty/motty ] || { echo "motty binary not found in the tarball" >&2; exit 1; }

rm -rf stage motty.tar.gz
