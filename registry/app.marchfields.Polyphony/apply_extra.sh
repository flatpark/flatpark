#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The download is the
# official payload published by upstream's release CI: the files its own
# Flatpak build installs (bin, lib, share), tarred under one versioned top
# directory. Unpack it and move that tree to a fixed path the wrapper execs.
# The desktop entry, icon, metainfo, D-Bus service and GSettings schemas the
# app reads at launch are shipped by the manifest at build time (schemas also
# arrive with the payload, found through XDG_DATA_DIRS).
# The vendor's bytes run unmodified — nothing is patched or recompiled.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f polyphony.tar.xz ] || { echo "missing extra-data: polyphony.tar.xz" >&2; exit 1; }

rm -rf stage polyphony
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid (1000) would abort it.
bsdtar --no-same-owner -xf polyphony.tar.xz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one top-level directory in the tarball" >&2; exit 1; }
mv "$top" polyphony
[ -x polyphony/bin/polyphony ] || { echo "polyphony launcher not found in the tarball" >&2; exit 1; }

rm -rf stage polyphony.tar.xz
