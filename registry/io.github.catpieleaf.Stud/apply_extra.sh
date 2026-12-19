#!/bin/sh
set -eu
# Runs offline at install time. Stud's download here is upstream's AppImage, a
# uruntime build: an ELF stub, then a small placeholder SquashFS whose AppRun
# only says "this is a DwarFS AppImage", then the real AppDir as a DwarFS
# image (since 2.1.3; 2.1.2 and earlier were SquashFS). It is never executed
# or mounted; dwarfsextract, from upstream DwarFS's static release tarball
# fetched alongside it, finds the DwarFS image inside the file
# (--image-offset=auto skips the stub and the placeholder) and unpacks it.
#
# The result is upstream's AppDir at /app/extra/stud. It is a sharun build:
# AppRun is the sharun launcher, which runs AppRun.sh (upstream's hooks, then
# bin/stud); bin/stud resolves the real executable in shared/bin and points
# the loader at the bundle's own libraries in shared/lib, its own glibc
# included. The wrapper execs AppRun; no byte of the vendor payload is
# touched. The desktop file, icons, MIME types and AppStream metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f stud.AppImage ] || { echo "missing extra-data: stud.AppImage" >&2; exit 1; }
[ -f dwarfs.tar.xz ] || { echo "missing extra-data: dwarfs.tar.xz" >&2; exit 1; }

rm -rf stud dwarfs-tools
mkdir stud dwarfs-tools

# Only the extractor, a static binary that needs nothing from the runtime.
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf dwarfs.tar.xz -C dwarfs-tools \
    --strip-components 2 '*/bin/dwarfsextract'
[ -x dwarfs-tools/dwarfsextract ] || { echo "dwarfsextract missing from dwarfs.tar.xz" >&2; exit 1; }

# --log-level=error: dwarfsextract restores each file's recorded owner and,
# where it can't (every file of a --user install, which runs unprivileged),
# logs a warning per file and carries on. Errors still show.
dwarfs-tools/dwarfsextract --image-offset=auto -i stud.AppImage -o stud \
    --log-level=error

# Fail with a clear message when upstream changes its layout, instead of
# shipping an app that cannot start: the AppImage's fixed entry point, the
# launcher it falls back to, the real executable behind it, and Rosemary,
# which runs the Roblox client.
[ -x stud/AppRun ]               || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x stud/bin/stud ]             || { echo "bin/stud missing after unpack" >&2; exit 1; }
[ -x stud/shared/bin/stud ]      || { echo "shared/bin/stud missing after unpack" >&2; exit 1; }
[ -x stud/shared/bin/rosemary ]  || { echo "shared/bin/rosemary missing after unpack" >&2; exit 1; }

rm -rf stud.AppImage dwarfs.tar.xz dwarfs-tools
