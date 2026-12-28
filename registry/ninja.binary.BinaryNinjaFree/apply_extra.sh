#!/bin/sh
# Unpacks the official Binary Ninja Free Linux zip on the user's machine at
# install time. The zip has one top-level directory, binaryninja/, holding the
# executable, its bundled Qt 6 libraries (several of them symlinks), Qt
# plugins, LLDB, signatures and type libraries. It is staged whole at
# /app/extra/binaryninja, the stable path the wrapper starts.
set -eu

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f binaryninja_free_linux.zip ] || { echo "missing extra-data: binaryninja_free_linux.zip" >&2; exit 1; }

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring recorded owners would fail.
# bsdtar keeps the symlinks between the Qt library sonames.
rm -rf binaryninja .bn-unpack
mkdir .bn-unpack
bsdtar --no-same-owner -xf binaryninja_free_linux.zip -C .bn-unpack

[ -d .bn-unpack/binaryninja ] || { echo "no binaryninja/ directory in the zip" >&2; exit 1; }
mv .bn-unpack/binaryninja binaryninja
rm -rf .bn-unpack

# Fail the update check instead of shipping an app whose layout changed.
[ -f binaryninja/binaryninja ] || { echo "binaryninja executable missing after unpack" >&2; exit 1; }
[ -f binaryninja/qt.conf ]    || { echo "qt.conf missing after unpack" >&2; exit 1; }
[ -e binaryninja/libQt6Core.so.6 ] || { echo "bundled Qt 6 libraries missing after unpack" >&2; exit 1; }
[ -d binaryninja/qt/platforms ]    || { echo "Qt platform plugins missing after unpack" >&2; exit 1; }

chmod 755 binaryninja/binaryninja
[ -f binaryninja/crashpad_handler ] && chmod 755 binaryninja/crashpad_handler

rm -f binaryninja_free_linux.zip
