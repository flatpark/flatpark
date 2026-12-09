#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
[ -f reh-web.tar.gz ] || { echo "missing extra-data: reh-web.tar.gz" >&2; exit 1; }

rm -rf stage
mkdir stage
bsdtar --no-same-owner -xf reh-web.tar.gz -C stage
[ -x stage/node ] && [ -f stage/out/server-main.js ] &&
    [ -f stage/out/vs/code/browser/workbench/workbench.html ] ||
    { echo "expected the VSCodium Web Host install tree" >&2; exit 1; }

rm -rf reh-web
mv stage reh-web
rm reh-web.tar.gz
