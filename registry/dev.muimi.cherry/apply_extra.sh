#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The tarball is the
# developer's official Linux build: one versioned top directory with bin/ and
# share/. It is kept whole, unmodified, at the stable path the wrapper execs.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f cherry.tar.gz ] || { echo "missing extra-data: cherry.tar.gz" >&2; exit 1; }

rm -rf stage cherry
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring recorded owners would abort the unpack.
bsdtar --no-same-owner -xf cherry.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ -n "$top" ] && [ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] \
    || { echo "expected one top-level directory in the tarball" >&2; exit 1; }
# Cherry starts cherry-sign-in, its sign-in window, from its own directory.
for f in cherry cherry-sign-in; do
    [ -x "$top/bin/$f" ] || { echo "bin/$f not found in the tarball" >&2; exit 1; }
done

mv "$top" cherry
rm -rf stage cherry.tar.gz
