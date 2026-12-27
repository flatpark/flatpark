#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The portable archive
# holds one top-level folder (Inkrail-Linux-x64/, Inkrail-Linux-arm64/) with the
# self-contained .NET app: the `inkrail` launcher, its runtime, libinkrail-gtk.so
# and the ui/ folder it loads. The whole folder is kept at /app/extra/inkrail:
# the .NET host checks every file in inkrail.deps.json at start, so nothing is
# removed from it.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f inkrail.tar.gz ] || { echo "missing extra-data: inkrail.tar.gz" >&2; exit 1; }

rm -rf stage inkrail
mkdir stage
# --no-same-owner: on a system-wide install apply_extra runs as root with every
# capability dropped, so restoring the archive's recorded owner would fail.
bsdtar --no-same-owner -xf inkrail.tar.gz -C stage

# Read the folder name from the archive instead of assuming the arch suffix.
set -- stage/*/inkrail
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "expected exactly one */inkrail in the archive" >&2; exit 1; }
mv "${1%/inkrail}" inkrail
[ -d inkrail/ui ] && [ -f inkrail/libinkrail-gtk.so ] || { echo "inkrail/ui or libinkrail-gtk.so missing" >&2; exit 1; }
chmod +x inkrail/inkrail

rm -rf stage inkrail.tar.gz
