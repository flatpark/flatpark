#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The upstream
# artifact is the official Linux tarball: one versioned top-level directory
# (instally-<tag>-linux-x86_64/) containing the instally binary, LICENSE and
# README.md. Move it to a stable path so the wrapper works across updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive="instally-linux-x86_64.tar.gz"
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

rm -rf instally staging
mkdir staging
# --no-same-owner: a system-wide install runs apply_extra as root with all
# capabilities dropped, where restoring archive uid/gid would abort extraction.
bsdtar --no-same-owner -xf "$archive" -C staging

set -- staging/*/
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected one top-level directory in the tarball, found: $*" >&2; exit 1; }
mv "$1" instally
[ -x instally/instally ] || { echo "instally/instally not found in the tarball" >&2; exit 1; }

rm -rf staging "$archive"
