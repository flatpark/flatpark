#!/bin/sh
set -eu

# Runs offline at install time and on every update. The download is Boot
# Mate's official Linux archive from its GitHub release, built by Boot Mate's
# own CI against the GNOME runtime: bootmate/bin/bootmate, its translations
# and the licence. GTK and libadwaita come from the runtime. The binary runs
# unmodified.

cd "${EXTRA_ROOT:-/app/extra}"

[ -f bootmate.tar.xz ] || { echo "missing extra-data: bootmate.tar.xz" >&2; exit 1; }

# Runs again on every update in the same /app/extra: drop the old tree first.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring the recorded uid/gid would abort the unpack.
rm -rf bootmate
bsdtar --no-same-owner -xf bootmate.tar.xz
[ -f bootmate/bin/bootmate ] || { echo "bootmate/bin/bootmate not found in bootmate.tar.xz" >&2; exit 1; }
chmod +x bootmate/bin/bootmate

rm -f bootmate.tar.xz
