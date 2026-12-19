#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The
# developer's portable tarball is one folder, rollcopy/: usr/bin holds the
# rollcopy binary and the ffmpeg and ffprobe it converts videos with, usr/lib
# the libraries those need that the runtime lacks (each binary finds them
# through an $ORIGIN-relative RPATH). Keep the folder whole at the stable path
# the wrapper runs: /app/extra/rollcopy.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f rollcopy.tar.gz ] || { echo "missing extra-data: rollcopy.tar.gz" >&2; exit 1; }

rm -rf stage rollcopy
mkdir stage
# --no-same-owner: a system-wide apply_extra runs as root with every
# capability dropped and cannot restore archive ownership.
bsdtar --no-same-owner -xf rollcopy.tar.gz -C stage
for bin in rollcopy ffmpeg ffprobe; do
    [ -x "stage/rollcopy/usr/bin/$bin" ] || { echo "$bin not found in the tarball" >&2; exit 1; }
done
mv stage/rollcopy rollcopy
rm -rf stage rollcopy.tar.gz
