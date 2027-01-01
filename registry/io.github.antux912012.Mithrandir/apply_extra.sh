#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f mithrandir.deb ] || { echo "missing extra-data: mithrandir.deb" >&2; exit 1; }

rm -rf stage mithrandir
mkdir stage
if command -v bsdtar >/dev/null 2>&1; then
    bsdtar -xOf mithrandir.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
elif command -v ar >/dev/null 2>&1; then
    ar -x mithrandir.deb
    tar --no-same-owner -xf data.tar.* -C stage
    rm -f control.tar.* debian-binary data.tar.*
else
    echo "Neither bsdtar nor ar found" >&2
    exit 1
fi
[ -f stage/usr/bin/mithrandir ] || { echo "mithrandir binary not found in .deb" >&2; exit 1; }

mv stage/usr/bin/mithrandir mithrandir
chmod +x mithrandir

if [ -f stage/usr/libexec/mithrandir-glamdring-helper ]; then
    mkdir -p libexec
    mv stage/usr/libexec/mithrandir-glamdring-helper libexec/mithrandir-glamdring-helper
    chmod +x libexec/mithrandir-glamdring-helper
fi

rm -rf stage mithrandir.deb
