#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Keep the
# Debian payload's usr tree together at the path expected by the wrappers.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

archive=solidcraft.deb
[ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }

# The runtime's bsdtar reads the Debian archive. A system install runs
# apply_extra as root without capabilities, so skip restoring archive owners.
stage="$(mktemp -d ./solidcraft-stage.XXXXXX)"
trap 'rm -rf "$stage"' EXIT
bsdtar -xOf "$archive" 'data.tar*' | bsdtar --no-same-owner -xf - -C "$stage"

for b in solidcraft solidcraft-cli; do
  [ -x "$stage/usr/bin/$b" ] || { echo "usr/bin/$b not found in $archive" >&2; exit 1; }
done

rm -rf solidcraft
mv "$stage/usr" solidcraft
rm -f "$archive"
