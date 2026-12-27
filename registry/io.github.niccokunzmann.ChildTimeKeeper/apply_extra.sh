#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Unpacks
# upstream's release tree, untouched, to /app/extra/child-time-keeper: the
# prefix it was built for. The desktop entry, metainfo and icon come from the
# manifest at build time, since Flatpak exports them before any extra-data
# exists.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f child-time-keeper.tar.xz ] || { echo "missing extra-data: child-time-keeper.tar.xz" >&2; exit 1; }

rm -rf child-time-keeper
mkdir child-time-keeper
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring the archive's uid/gid would fail.
bsdtar --no-same-owner -xf child-time-keeper.tar.xz -C child-time-keeper

# A tree missing any of these installs fine and then cannot start, or cannot
# record voice messages; fail the install instead.
for f in bin/child-time-keeper share/child-time-keeper/child_time_keeper/__main__.py \
         lib/libportaudio.so.2; do
    [ -e "child-time-keeper/$f" ] || { echo "missing from the release tree: $f" >&2; exit 1; }
done

# The wheels are built for one Python. After a runtime bump to another Python
# the imports would fail at start; fail the install instead.
py="$(python3 -c 'import sys; print("python%d.%d" % sys.version_info[:2])')"
[ -d "child-time-keeper/lib/$py/site-packages" ] || {
    echo "the release tree has no wheels for the runtime's $py" >&2; exit 1; }

rm -f child-time-keeper.tar.xz
