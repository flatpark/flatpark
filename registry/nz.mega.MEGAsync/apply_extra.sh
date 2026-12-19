#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Unpacks the
# jing2uo/megasync-release tarball: one top-level megasync/ directory with
# bin/ (the launcher script, MEGA's megasync binary and its gfxworker helper),
# lib/ (the Qt 6 build MEGAsync was compiled against, MEGA's FFmpeg and the few
# libraries the runtime lacks), plugins/ and qml/. It is staged whole at
# /app/extra/megasync.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time — extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f megasync.tar.zst ] || { echo "missing extra-data: megasync.tar.zst" >&2; exit 1; }

rm -rf megasync
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
zstd -dc megasync.tar.zst | tar --no-same-owner -xf -

# Check the launcher and the binary it runs, so a tarball that unpacked but
# changed its layout fails here rather than at launch.
[ -x megasync/bin/megasync ]     || { echo "megasync launcher missing after unpack" >&2; exit 1; }
[ -x megasync/bin/megasync.bin ] || { echo "megasync binary missing after unpack" >&2; exit 1; }

rm -f megasync.tar.zst
