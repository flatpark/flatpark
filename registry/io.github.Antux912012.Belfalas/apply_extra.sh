#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f belfalas-flatpak.tar.gz ] || { echo "missing extra-data: belfalas-flatpak.tar.gz" >&2; exit 1; }

rm -rf stage io.github.Antux912012.Belfalas bin lib share
mkdir stage

if command -v bsdtar >/dev/null 2>&1; then
    bsdtar --no-same-owner -xf belfalas-flatpak.tar.gz -C stage
elif command -v tar >/dev/null 2>&1; then
    tar --no-same-owner -xzf belfalas-flatpak.tar.gz -C stage
else
    echo "Neither bsdtar nor tar found" >&2
    exit 1
fi

[ -f stage/bin/io.github.Antux912012.Belfalas ] || { echo "Belfalas binary not found in Flatpak archive" >&2; exit 1; }

mv stage/bin/io.github.Antux912012.Belfalas io.github.Antux912012.Belfalas
chmod +x io.github.Antux912012.Belfalas

if [ -d stage/bin ] && [ -n "$(ls -A stage/bin 2>/dev/null)" ]; then
    mkdir -p bin
    cp -a stage/bin/* bin/
    chmod +x bin/* 2>/dev/null || true
fi

if [ -d stage/lib ] && [ -n "$(ls -A stage/lib 2>/dev/null)" ]; then
    mkdir -p lib
    cp -a stage/lib/* lib/
fi

if [ -d stage/share ] && [ -n "$(ls -A stage/share 2>/dev/null)" ]; then
    mkdir -p share
    cp -a stage/share/* share/
fi

rm -rf stage belfalas-flatpak.tar.gz
