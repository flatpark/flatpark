#!/bin/sh
set -eu
cd "${EXTRA_ROOT:-/app/extra}"
test -f ovenbird.deb
test -f tectonic.tar.gz
test -f tectonic-resources.tar.xz
test -f poppler-glib.tar.xz
rm -rf stage app
mkdir stage app
bsdtar -xOf ovenbird.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
test -x stage/usr/bin/ovenbird
test -d stage/usr/share/io.github.diegopn.ovenbird/templates
mv stage/usr app/usr
mkdir -p app/bin app/tectonic-cache
bsdtar --no-same-owner -xzf tectonic.tar.gz -C app/bin
test -x app/bin/tectonic
bsdtar --no-same-owner -xJf tectonic-resources.tar.xz -C app/tectonic-cache
test -d app/tectonic-cache/bundles
printf "%s\n" "f46a02db6ee007105cef8434ad652a79091c56d8a3de6283844ca741dc95b11d" > app/tectonic-cache/SEED_VERSION
# The shared stack supplies libpoppler-glib.so.8 for the PDF preview.
rm -rf poppler-glib
bsdtar --no-same-owner -xJf poppler-glib.tar.xz
test -e poppler-glib/lib/libpoppler-glib.so.8
rm -rf stage ovenbird.deb tectonic.tar.gz tectonic-resources.tar.xz poppler-glib.tar.xz
