#!/bin/sh
set -eu
(set -o pipefail) 2>/dev/null && set -o pipefail || true
cd "${EXTRA_ROOT:-/app/extra}"
[ -f app.deb ] || { echo "missing app.deb" >&2; exit 1; }
rm -rf stage app
mkdir stage
bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/monochromedesktop ] || { echo "binary missing" >&2; exit 1; }
[ -d 'stage/usr/lib/Monochrome Desktop' ] || { echo "resources missing" >&2; exit 1; }
mkdir app
mv stage/usr app/usr
ln -s monochromedesktop app/usr/bin/io.github.monochrome_music.MonochromeDesktop
rm -rf stage app.deb
