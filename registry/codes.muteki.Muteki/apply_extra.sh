#!/bin/sh
set -eu

# Runs offline at install time. Upstream's Muteki-Web tarball is the official
# Linux build: one version-stamped top directory (muteki-web-<ver>) holding
# bin/muteki-server, the static frontend and the Cursor SDK worker. Rename it
# to a stable path the wrapper execs.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f muteki.tar.gz ] || { echo "missing extra-data: muteki.tar.gz" >&2; exit 1; }

rm -rf stage muteki
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
tar --no-same-owner -xzf muteki.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
if [ -z "$top" ] || [ "$(printf '%s\n' "$top" | wc -l)" -ne 1 ]; then
    echo "expected one top-level directory" >&2
    exit 1
fi
mv "$top" muteki
[ -x muteki/bin/muteki-server ] || { echo "muteki-server not found in the tarball" >&2; exit 1; }
[ -f muteki/frontend/index.html ] || { echo "web frontend not found in the tarball" >&2; exit 1; }

rm -rf stage muteki.tar.gz

# TypeBox (npm tarball, top directory "package"): the schema library Muteki's
# Pi planner extension imports when the Pi build does not ship it. The wrapper
# links /app/extra/typebox next to its Pi launcher.
[ -f typebox.tgz ] || { echo "missing extra-data: typebox.tgz" >&2; exit 1; }
rm -rf typebox stage-typebox
mkdir stage-typebox
tar --no-same-owner -xzf typebox.tgz -C stage-typebox
[ -d stage-typebox/package ] || { echo "unexpected TypeBox tarball layout" >&2; exit 1; }
mv stage-typebox/package typebox
[ -f typebox/package.json ] || { echo "TypeBox package.json not found in the tarball" >&2; exit 1; }
rm -rf stage-typebox typebox.tgz
