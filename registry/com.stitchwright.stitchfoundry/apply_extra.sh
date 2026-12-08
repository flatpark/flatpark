#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships one tarball whose top directory
# is version-stamped (stitchfoundry-<ver>-linux-<arch>). Unpack it and rename
# that directory to a stable path the wrappers exec. The desktop file, icon
# and AppStream metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f stitchfoundry.tar.gz ] || { echo "missing extra-data: stitchfoundry.tar.gz" >&2; exit 1; }

# org.freedesktop.Platform ships tar + gzip.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
tar --no-same-owner -xzf stitchfoundry.tar.gz
d="$(echo stitchfoundry-*-linux-*)"
[ -d "$d" ] || { echo "StitchFoundry app dir not found in tarball" >&2; exit 1; }
rm -rf stitchfoundry
mv "$d" stitchfoundry
[ -x stitchfoundry/bin/stitchfoundry ] || { echo "stitchfoundry not found" >&2; exit 1; }
[ -x stitchfoundry/bin/stitchfoundry-cli ] || { echo "stitchfoundry-cli not found" >&2; exit 1; }

rm -f stitchfoundry.tar.gz
