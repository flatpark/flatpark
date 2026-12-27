#!/bin/sh
set -eu

# Runs offline at install time. The download is the /app tree that TunaOS's
# Ghostty Flatpak CI builds from upstream Ghostty (tuna-os/blueshell,
# publish-ghostty-flatpak.yml), exported as a release tarball per
# architecture. It is unpacked, never executed; the wrapper runs its
# ghostty.bin from /app/extra/ghostty.

[ -f ghostty.tar.gz ] || { echo "missing extra-data: ghostty.tar.gz" >&2; exit 1; }

rm -rf ghostty
mkdir -p ghostty
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf ghostty.tar.gz -C ghostty

[ -x ghostty/bin/ghostty.bin ]   || { echo "bin/ghostty.bin missing after unpack" >&2; exit 1; }
[ -d ghostty/share/ghostty ]     || { echo "share/ghostty missing after unpack" >&2; exit 1; }
[ -d ghostty/share/terminfo ]    || { echo "share/terminfo missing after unpack" >&2; exit 1; }

rm -f ghostty.tar.gz
