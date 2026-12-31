#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# the official Linux build as a .tar.gz with a single version-stamped top
# directory (lorecraft-v<ver>-linux-x86_64/) holding the lorecraft,
# lorecraft-cli and lorecraft-mcp binaries. Rename that directory to a stable
# path the wrappers exec across updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=lorecraft.tar.gz
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the tarball's owner would fail.
tar --no-same-owner -xzf "$archive"
app_dir="$(find . -maxdepth 1 -type d -name 'lorecraft-*' | sort | head -n1)"
[ -n "$app_dir" ] || { echo "no lorecraft-* directory in tarball" >&2; exit 1; }

rm -rf lorecraft
mv "$app_dir" lorecraft

for b in lorecraft lorecraft-cli lorecraft-mcp; do
  [ -x "lorecraft/$b" ] || { echo "lorecraft/$b not found in tarball" >&2; exit 1; }
done

rm -f "$archive"
