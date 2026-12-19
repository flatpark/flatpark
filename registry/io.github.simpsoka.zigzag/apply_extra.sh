#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships one tarball whose top directory
# is version-stamped (ZigZag-<ver>-x86_64-linux). Unpack it and rename that
# directory to a stable path the wrappers exec. The desktop file, icon and
# AppStream metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f zigzag.tar.gz ] || { echo "missing extra-data: zigzag.tar.gz" >&2; exit 1; }

# org.freedesktop.Platform ships tar + gzip.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
tar --no-same-owner -xzf zigzag.tar.gz
d="$(echo ZigZag-*-x86_64-linux)"
[ -d "$d" ] || { echo "ZigZag app dir not found in tarball" >&2; exit 1; }
rm -rf zigzag
mv "$d" zigzag
[ -x zigzag/zigzag-studio ] || { echo "zigzag-studio not found" >&2; exit 1; }
[ -x zigzag/zigzag ] || { echo "zigzag not found" >&2; exit 1; }
[ -x zigzag/zigzag-mcp ] || { echo "zigzag-mcp not found" >&2; exit 1; }

rm -f zigzag.tar.gz
