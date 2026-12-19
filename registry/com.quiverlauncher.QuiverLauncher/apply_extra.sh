#!/bin/sh
set -eu
# Runs offline at install time. Quiver Launcher's download here is upstream's
# AppImage, a uruntime build whose AppDir is a DwarFS image appended to an ELF
# stub. It is never executed or mounted; dwarfsextract, from upstream DwarFS's
# static release tarball fetched alongside it, finds the DwarFS image inside
# the file (--image-offset=auto) and unpacks it.
#
# The result is upstream's AppDir at /app/extra/quiver. It is a sharun build,
# like Stud's: AppRun is the sharun launcher, which runs AppRun.sh (upstream's
# hooks, then bin/quiver-launcher); bin/quiver-launcher resolves the real
# executable in shared/bin and points the loader at the bundle's own libraries
# in shared/lib, its own glibc included. CEF (libcef.so and Chromium's files)
# sits in bin/ beside it. The wrapper execs AppRun; no byte of the vendor
# payload is touched. The desktop file, icon and AppStream metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f quiver.AppImage ] || { echo "missing extra-data: quiver.AppImage" >&2; exit 1; }
[ -f dwarfs.tar.xz ] || { echo "missing extra-data: dwarfs.tar.xz" >&2; exit 1; }

rm -rf quiver dwarfs-tools
mkdir quiver dwarfs-tools

# Only the extractor, a static binary that needs nothing from the runtime.
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf dwarfs.tar.xz -C dwarfs-tools \
    --strip-components 2 '*/bin/dwarfsextract'
[ -x dwarfs-tools/dwarfsextract ] || { echo "dwarfsextract missing from dwarfs.tar.xz" >&2; exit 1; }

# --log-level=error: dwarfsextract restores each file's recorded owner and,
# where it can't (every file of a --user install, which runs unprivileged),
# logs a warning per file and carries on. Errors still show.
dwarfs-tools/dwarfsextract --image-offset=auto -i quiver.AppImage -o quiver \
    --log-level=error

# Fail with a clear message when upstream changes its layout, instead of
# shipping an app that cannot start: the AppImage's fixed entry point, the
# launcher it falls back to, the real executable behind it, and CEF.
[ -x quiver/AppRun ]                       || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x quiver/bin/quiver-launcher ]          || { echo "bin/quiver-launcher missing after unpack" >&2; exit 1; }
[ -x quiver/shared/bin/quiver-launcher ]   || { echo "shared/bin/quiver-launcher missing after unpack" >&2; exit 1; }
[ -f quiver/bin/libcef.so ]                || { echo "bin/libcef.so missing after unpack" >&2; exit 1; }

rm -rf quiver.AppImage dwarfs.tar.xz dwarfs-tools
