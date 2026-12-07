#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f patina.tar.gz ] || { echo "missing extra-data: patina.tar.gz" >&2; exit 1; }

rm -rf patina
mkdir -p patina
# A system-wide install runs apply_extra as root with capabilities dropped.
bsdtar --no-same-owner --strip-components=1 -xzf patina.tar.gz -C patina

[ -x patina/bin/patina ] || { echo "patina/bin/patina missing after unpack" >&2; exit 1; }
[ -x patina/bin/yt-dlp ] || { echo "patina/bin/yt-dlp missing after unpack" >&2; exit 1; }
[ -x patina/bin/deno ]   || { echo "patina/bin/deno missing after unpack" >&2; exit 1; }
[ -e patina/lib/libmpv.so.2 ] || { echo "patina/lib/libmpv.so.2 missing after unpack" >&2; exit 1; }

rm -f patina.tar.gz
