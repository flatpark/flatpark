#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream's portable
# tarball has one versioned top directory (njmule-<version>-linux-<arch>/)
# holding `njmule-gui`, `njmule`, docs and licenses. Move it to a stable path
# (/app/extra/njmule) so the wrappers stay identical across updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f njmule.tar.xz ] || { echo "missing extra-data: njmule.tar.xz" >&2; exit 1; }

rm -rf stage njmule
mkdir stage
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring uid/gid from the tarball would abort it.
bsdtar --no-same-owner -xf njmule.tar.xz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one top-level directory in njmule.tar.xz" >&2; exit 1; }
mv "$top" njmule

[ -x njmule/njmule-gui ] || { echo "njmule-gui binary not found in tarball" >&2; exit 1; }
[ -x njmule/njmule ] || { echo "njmule engine binary not found in tarball" >&2; exit 1; }

rm -rf stage njmule.tar.xz
