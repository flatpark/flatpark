#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# ILSpy for Linux as a self-contained .NET build in a zip: a flat directory
# with the ILSpy apphost executable, its managed assemblies, the bundled
# .NET runtime (libcoreclr and friends) and native libraries (SkiaSharp,
# HarfBuzz). Nothing is compiled; the tree is staged whole at
# /app/extra/ilspy, the stable path the wrapper execs.
#
# The zip is a flat archive (every file at the top level, no directory), so
# extracting it straight into ilspy/ gives the tree directly. bsdtar reads
# it; --no-same-owner because a system-wide install runs this as root with
# every capability dropped and restoring ownership would abort the unpack.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f ilspy.zip ] || { echo "missing extra-data: ilspy.zip" >&2; exit 1; }

rm -rf ilspy
mkdir ilspy
bsdtar --no-same-owner -xf ilspy.zip -C ilspy

# Fail at install time if an upstream release changes the payload layout.
# Every file listed in ILSpy.deps.json must be present: deleting or renaming
# one aborts the app at start, so nothing in the tree is pruned.
[ -f ilspy/ILSpy.deps.json ] || { echo "no ILSpy.deps.json in the payload" >&2; exit 1; }
[ -f ilspy/ILSpy ] || { echo "no ILSpy executable in the payload" >&2; exit 1; }
chmod 755 ilspy/ILSpy
if [ -f ilspy/createdump ]; then
    chmod 755 ilspy/createdump
fi

rm -f ilspy.zip
