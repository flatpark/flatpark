#!/bin/sh
set -eu

# Runs offline at install time. Upstream ships amd64 NW.js as a .deb with the
# app tree under /opt/openpublisher. Keep it at a stable path the wrapper execs.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f openpublisher.deb ] || { echo "missing extra-data: openpublisher.deb" >&2; exit 1; }

rm -rf stage app
mkdir stage
bsdtar -xOf openpublisher.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

[ -x stage/opt/openpublisher/openpublisher ] \
    || { echo "/opt/openpublisher/openpublisher missing in .deb" >&2; exit 1; }
[ -f stage/opt/openpublisher/package.json ] \
    || { echo "package.json missing beside the NW.js binary" >&2; exit 1; }

mv stage/opt/openpublisher app
chmod -R a-s app
rm -rf stage openpublisher.deb