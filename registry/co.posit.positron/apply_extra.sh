#!/bin/bash
set -euo pipefail

cd "${EXTRA_ROOT:-/app/extra}"
rm -rf stage positron portable-r
mkdir stage portable-r

# System installs unpack as root without capabilities.
bsdtar -xOf positron.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
mv stage/usr/share/positron positron
chmod a-s positron/chrome-sandbox
test -x positron/positron

bsdtar --no-same-owner --strip-components=1 -xf portable-r.tar.gz -C portable-r
test -x portable-r/bin/R
# Positron reads the first R_HOME_DIR assignment before running R. Keep
# Portable R's later relocation logic for normal launcher execution.
sed -i '0,/^R_HOME_DIR="\/opt\/R\//s|^R_HOME_DIR="/opt/R/[^"]*/lib/R"$|R_HOME_DIR="/app/extra/portable-r/lib/R"|' portable-r/bin/R
grep -qx 'R_HOME_DIR="/app/extra/portable-r/lib/R"' portable-r/bin/R
test -f portable-r/lib/R/lib/libR.so

rm -rf stage positron.deb portable-r.tar.gz
