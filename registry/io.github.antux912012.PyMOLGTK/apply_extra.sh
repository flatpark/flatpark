#!/bin/sh
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f pymol-gtk-flatpak.tar.gz ] || { echo "missing extra-data: pymol-gtk-flatpak.tar.gz" >&2; exit 1; }

rm -rf stage bin lib share
mkdir stage

bsdtar --no-same-owner -xf pymol-gtk-flatpak.tar.gz -C stage \
    --exclude='lib/debug*' --exclude='lib/cmake*' --exclude='share/gir-1.0*' \
    --exclude='share/glm*' --exclude='share/cmake*' --exclude='share/pkgconfig*' \
    --exclude='bin/f2py' --exclude='bin/numpy-config'

[ -d stage/lib ] || { echo "PyMOL-GTK lib directory not found in archive" >&2; exit 1; }

for dir in bin lib share; do
    if [ -d "stage/$dir" ] && [ -n "$(ls -A "stage/$dir" 2>/dev/null)" ]; then
        mkdir -p "$dir"
        cp -a "stage/$dir/." "$dir/"
    fi
done

chmod +x bin/* 2>/dev/null || true
rm -rf stage pymol-gtk-flatpak.tar.gz
