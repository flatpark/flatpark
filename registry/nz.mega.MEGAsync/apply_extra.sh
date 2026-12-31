#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Unpacks MEGA's
# official Fedora 45 megasync .rpm and the Fedora 45 packages it needs (Qt 6
# and the few libraries the runtime lacks), all unmodified, into one tree at
# /app/extra/megasync with Fedora's layout: usr/bin, usr/lib64 (Qt and the
# libraries), usr/lib64/qt6/{plugins,qml}, and opt/megasync/lib (MEGA's FFmpeg).
# The binary finds its resources at <bindir>/../share/megasync/resources.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time — extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f megasync.rpm ] || { echo "missing extra-data: megasync.rpm" >&2; exit 1; }

rm -rf megasync
mkdir megasync
# bsdtar (libarchive) reads .rpm directly. --no-same-owner: on a system-wide
# install Flatpak runs apply_extra as root with every capability dropped, so
# restoring an archive's recorded uid/gid fails and aborts the unpack even
# though every member extracted fine.
for rpm in *.rpm; do
    bsdtar --no-same-owner -xf "$rpm" -C megasync
done

[ -x megasync/usr/bin/megasync ]          || { echo "megasync binary missing after unpack" >&2; exit 1; }
[ -e megasync/usr/lib64/libQt6Core.so.6 ] || { echo "Qt missing after unpack" >&2; exit 1; }

rm -f ./*.rpm
