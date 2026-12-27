#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships one tarball whose top directory
# is version-stamped (notecraft-<ver>-linux-<arch>). The demo notebook and the
# voice model live under share/ next to bin/, and the editor looks there, so
# unpack that directory and rename it to a stable path. The desktop file, icon
# and AppStream metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f notecraft.tar.gz ] || { echo "missing extra-data: notecraft.tar.gz" >&2; exit 1; }

# org.freedesktop.Platform ships tar + gzip.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
tar --no-same-owner -xzf notecraft.tar.gz
d="$(echo notecraft-*-linux-*)"
[ -d "$d" ] || { echo "NoteCraft app dir not found in tarball" >&2; exit 1; }
rm -rf notecraft
mv "$d" notecraft
[ -x notecraft/bin/notecraft ] || { echo "notecraft not found" >&2; exit 1; }
[ -x notecraft/bin/notecraft-cli ] || { echo "notecraft-cli not found" >&2; exit 1; }
[ -d notecraft/share/notecraft/demo/welcome-to-notecraft ] || { echo "demo notebook not found" >&2; exit 1; }

rm -f notecraft.tar.gz
