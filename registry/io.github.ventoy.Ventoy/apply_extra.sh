#!/bin/sh
set -eu

archive=ventoy-linux.tar.gz
mkdir unpack
tar --no-same-owner -xf "$archive" -C unpack

set -- unpack/ventoy-*
if [ "$#" -ne 1 ] || [ ! -x "$1/VentoyGUI.x86_64" ] ||
    [ ! -x "$1/VentoyGUI.aarch64" ] || [ ! -f "$1/boot/boot.img" ]; then
    echo 'Ventoy: unexpected layout in the upstream Linux archive' >&2
    exit 1
fi

mv "$1" ventoy
rmdir unpack
rm "$archive"
