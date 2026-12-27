#!/bin/sh
set -eu

cd "${EXTRA_ROOT:-/app/extra}"

# Keep the bin/lib relationship used by Tauri to find its packaged resources.
mkdir stage
bsdtar -xOf applio.deb 'data.tar*' > stage/data.tar
bsdtar --no-same-owner -xf stage/data.tar -C stage
test -x stage/usr/bin/applio-desktop
test -f stage/usr/lib/Applio/app/requirements.txt
mv stage/usr/bin stage/usr/lib .

# Install PortAudio separately so no Debian library shadows the runtime.
mkdir stage/portaudio lib/portaudio
bsdtar -xOf libportaudio2.deb 'data.tar*' > stage/data.tar
bsdtar --no-same-owner -xf stage/data.tar -C stage/portaudio
portaudio=stage/portaudio/usr/lib/$(uname -m)-linux-gnu
test -f "$portaudio/libportaudio.so.2"
cp -a "$portaudio"/libportaudio.so.2* lib/portaudio/
rm -rf stage applio.deb libportaudio2.deb
