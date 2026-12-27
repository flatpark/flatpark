#!/bin/sh
set -eu

# Runs offline at install time. The official tarball has no top directory:
# the editor, the codec helper and its manifest sit side by side. The helper
# is found next to the running binary, so unpack into one stable directory
# and leave those files together. The desktop file, icon and AppStream
# metainfo are shipped by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f paintcraft.tar.gz ] || { echo "missing extra-data: paintcraft.tar.gz" >&2; exit 1; }

# org.freedesktop.Platform ships tar + gzip.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
rm -rf paintcraft
mkdir paintcraft
tar --no-same-owner -xzf paintcraft.tar.gz -C paintcraft
[ -x paintcraft/paintcraft ] || { echo "paintcraft not found" >&2; exit 1; }
[ -x paintcraft/paintcraft-codec-worker ] || { echo "paintcraft-codec-worker not found" >&2; exit 1; }
[ -f paintcraft/paintcraft-codec-worker.json ] || { echo "codec helper manifest not found" >&2; exit 1; }

rm -f paintcraft.tar.gz
