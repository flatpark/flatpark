#!/bin/sh
set -eu

# Runs offline at install time. The official Linux tarball holds one top-level
# directory, wu.app/, with bin/wu (the CLI launcher), libexec/wu-editor (the
# editor itself) and the bundled X11/xkbcommon libraries in lib/. Keep the tree
# as shipped under a fixed path so the wrapper works across updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f wu.tar.gz ] || { echo "missing extra-data: wu.tar.gz" >&2; exit 1; }

rm -rf stage wu.app
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf wu.tar.gz -C stage

[ -d stage/wu.app ] || { echo "expected wu.app/ in the tarball" >&2; exit 1; }
[ -x stage/wu.app/libexec/wu-editor ] || { echo "wu-editor not found in the tarball" >&2; exit 1; }
[ -x stage/wu.app/bin/wu ] || { echo "wu CLI not found in the tarball" >&2; exit 1; }
mv stage/wu.app wu.app

rm -rf stage wu.tar.gz
