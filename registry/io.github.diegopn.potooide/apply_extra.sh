#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"
test -f potoo-ide.deb
rm -rf stage app
mkdir stage
bsdtar -xOf potoo-ide.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
test -x stage/usr/bin/potoo-ide
test -f stage/usr/share/potoo-ide/fonts/InterVariable.ttf
test -f stage/usr/share/potoo-ide/fonts/JetBrainsMono-Regular.ttf
test -f stage/usr/share/potoo-ide/fonts/JetBrainsMono-Bold.ttf
test -d stage/usr/share/icons/hicolor/scalable/actions
mkdir app
mv stage/usr app/usr
rm -rf stage potoo-ide.deb
