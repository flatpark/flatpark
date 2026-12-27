#!/bin/sh
set -eu

# Runs offline at install and update time in /app/extra (as root without
# capabilities on system-wide installs). Unpacks the official RadicleGIT
# tarball and the official Radicle CLI musl tarball into fixed directories so
# the wrapper stays stable across version updates.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f radiclegit.tar.gz ] || { echo "missing extra-data: radiclegit.tar.gz" >&2; exit 1; }
[ -f radicle.tar.xz ]    || { echo "missing extra-data: radicle.tar.xz" >&2; exit 1; }

rm -rf _stage_app _stage_rad radiclegit radicle
mkdir -p _stage_app _stage_rad

# --no-same-owner is required for system-wide Flatpak installs where
# apply_extra runs as root with capabilities dropped.
bsdtar --no-same-owner -xzf radiclegit.tar.gz -C _stage_app
bsdtar --no-same-owner -xJf radicle.tar.xz -C _stage_rad

app_dir="$(find _stage_app -mindepth 1 -maxdepth 1 -type d | head -n 1)"
[ -n "$app_dir" ] || { echo "radiclegit.tar.gz did not contain a top-level directory" >&2; exit 1; }
mv "$app_dir" radiclegit

rad_dir="$(find _stage_rad -mindepth 1 -maxdepth 1 -type d | head -n 1)"
[ -n "$rad_dir" ] || { echo "radicle.tar.xz did not contain a top-level directory" >&2; exit 1; }
mv "$rad_dir" radicle

# Verify expected entrypoints and binaries exist before finishing unpack.
[ -f radiclegit/radiclegit_app/main.py ] || { echo "radiclegit_app/main.py missing after unpack" >&2; exit 1; }
[ -x radicle/bin/rad ]                   || { echo "rad binary missing after unpack" >&2; exit 1; }
[ -x radicle/bin/radicle-node ]          || { echo "radicle-node binary missing after unpack" >&2; exit 1; }
[ -x radicle/bin/git-remote-rad ]        || { echo "git-remote-rad binary missing after unpack" >&2; exit 1; }

rm -rf _stage_app _stage_rad radiclegit.tar.gz radicle.tar.xz
