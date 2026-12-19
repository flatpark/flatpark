#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships the Electron app as a tarball
# whose single top-level directory is version-stamped (SOMA-<ver>-linux-x64).
# Unpack it and rename that directory to a stable path the wrapper execs.
# Chromium, ffmpeg and the bundled Python runtime are inside. The desktop
# file, icon and AppStream metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f soma.tar.gz ] || { echo "missing extra-data: soma.tar.gz" >&2; exit 1; }

# org.freedesktop.Platform ships tar + gzip.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
tar --no-same-owner -xzf soma.tar.gz
d="$(echo SOMA-*-linux-x64)"
[ -d "$d" ] || { echo "SOMA app dir not found in tarball" >&2; exit 1; }
rm -rf soma
mv "$d" soma
[ -x soma/soma-app ] || { echo "soma-app binary not found" >&2; exit 1; }

rm -f soma.tar.gz
