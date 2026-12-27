#!/bin/sh
set -eu

# Runs offline at install time and on every update, in /app/extra.
# The upstream artifact is the official release tarball: one top-level
# directory forge-runner-<version>-x86_64/ with bin/forge-runner (built in the
# GNOME 51 SDK; GTK and libadwaita come from the runtime). The vendor's bytes
# run unmodified. Desktop file, icon and metainfo are shipped by the manifest
# at build time, since Flatpak exports them before this download exists.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f forge-runner.tar.gz ] || { echo "missing extra-data: forge-runner.tar.gz" >&2; exit 1; }

# The script runs again on every update: drop the previous copy first.
rm -rf forge-runner .stage
mkdir .stage

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's recorded uid/gid
# fails and aborts the unpack.
tar --no-same-owner -xzf forge-runner.tar.gz -C .stage

# The top-level directory carries the version: match it, require exactly one.
count=0
top=
for d in .stage/forge-runner-*-x86_64; do
    [ -d "$d" ] || continue
    count=$((count + 1))
    top=$d
done
[ "$count" -eq 1 ] || { echo "expected one forge-runner-*-x86_64 directory, found $count" >&2; exit 1; }

mv "$top" forge-runner
[ -x forge-runner/bin/forge-runner ] || { echo "binary not found in tarball" >&2; exit 1; }

rm -rf .stage forge-runner.tar.gz
