#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform.
# Unpacks the official PyInstaller --onedir Linux tarball into /app/extra/nvgram.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f nvgram.tar.gz ] || { echo "missing extra-data: nvgram.tar.gz" >&2; exit 1; }

rm -rf stage nvgram
mkdir stage
# --no-same-owner: system-wide installs run apply_extra as root without capabilities.
tar --no-same-owner -xzf nvgram.tar.gz -C stage

[ -x stage/nvgram/nvgram ] || { echo "nvgram binary not found in tarball" >&2; exit 1; }
mv stage/nvgram nvgram

rm -rf stage nvgram.tar.gz
