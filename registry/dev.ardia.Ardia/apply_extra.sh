#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=""
for candidate in ardia-*.tar.xz; do
    [ -f "$candidate" ] || continue
    [ -z "$archive" ] || { echo "multiple Ardia archives found" >&2; exit 1; }
    archive="$candidate"
done
[ -n "$archive" ] || { echo "missing Ardia extra-data archive" >&2; exit 1; }

rm -rf stage ardia
mkdir stage
# The runtime ships bsdtar. --no-same-owner is required for system installs,
# where apply_extra runs as root without CAP_CHOWN.
bsdtar --no-same-owner --strip-components 1 -xf "$archive" -C stage
[ -x stage/lib/ardia/ardia ] || { echo "ardia binary not found in Ardia archive" >&2; exit 1; }

mv stage ardia
rm -f "$archive"
