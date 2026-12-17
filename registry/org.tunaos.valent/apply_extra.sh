#!/bin/sh
set -eu

# Runs offline at install time. Valent for Tuna's Linux download is a
# tarball of the prebuilt /app tree its own Flatpak CI exports
# (tuna-os/valent, .github/workflows/tuna-release.yml): the same files its
# .flatpak bundle ships. It is unpacked, never executed; the tree lands at
# /app/extra/valent and the wrapper runs the vendor's own valent binary
# from it.
#
# The desktop file, icons, D-Bus service and AppStream metainfo are
# installed by the manifest at build time, since extra-data only arrives on
# the user's machine.

[ -f valent.tar.gz ] || { echo "missing extra-data: valent.tar.gz" >&2; exit 1; }

rm -rf valent
mkdir -p valent
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
bsdtar --no-same-owner -xf valent.tar.gz -C valent

[ -x valent/bin/valent ]                                  || { echo "bin/valent missing after unpack" >&2; exit 1; }
[ -f valent/share/glib-2.0/schemas/gschemas.compiled ]    || { echo "compiled schemas missing after unpack" >&2; exit 1; }
[ -f valent/share/dbus-1/services/org.tunaos.valent.service ] || { echo "not an org.tunaos.valent tree" >&2; exit 1; }

rm -f valent.tar.gz
