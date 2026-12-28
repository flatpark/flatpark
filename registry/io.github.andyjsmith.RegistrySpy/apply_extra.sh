#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's
# Linux tarball is a PyInstaller one-dir bundle with no top-level directory:
# the registryspy launcher, its img/ resources, the PySide6 (Qt 6) and
# shiboken6 Python packages and the bundled Python and system libraries all sit
# at the archive root. Unpack into a staging directory and move the tree to a
# fixed path so the wrapper works across updates.
# The vendor's bytes run unmodified — nothing is patched or recompiled.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f registryspy.tar.gz ] || { echo "missing extra-data: registryspy.tar.gz" >&2; exit 1; }

rm -rf stage registryspy
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's recorded uid/gid would
# abort it.
bsdtar --no-same-owner -xf registryspy.tar.gz -C stage

# Accept the current flat layout or a single wrapping directory, in case
# upstream adds one later.
if [ -x stage/registryspy ]; then
    mv stage registryspy
else
    top="$(find stage -mindepth 2 -maxdepth 2 -type f -name registryspy -perm -u+x)"
    [ -n "$top" ] && [ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] \
        || { echo "unexpected tarball layout: launcher not found" >&2; exit 1; }
    mv "$(dirname "$top")" registryspy
    rm -rf stage
fi

[ -x registryspy/registryspy ] || { echo "registryspy launcher missing after unpack" >&2; exit 1; }
[ -f registryspy/base_library.zip ] || { echo "base_library.zip missing after unpack" >&2; exit 1; }
[ -d registryspy/PySide6 ] || { echo "PySide6 bundle missing after unpack" >&2; exit 1; }

rm -f registryspy.tar.gz
