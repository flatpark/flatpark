#!/bin/sh
set -eu

# Runs offline during install. Extra-data files are materialized under the
# writable /app/extra directory. Stage the dbus-fast wheel for the GNOME
# runtime's Python, unpack the official Debian payload, then remove both
# downloaded archives and every temporary extraction directory.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

arch="$(uname -m)"
case "$arch" in
    x86_64|aarch64) ;;
    *) echo "unsupported arch: $arch" >&2; exit 1 ;;
esac

# dbus_fast.whl is a cp314 build and immurok-wrapper puts the python3.14 dir
# on PYTHONPATH. If a runtime bump changes the interpreter, fail here so the
# wheel, this dir and the wrapper get bumped together instead of the BLE
# helper silently losing dbus_fast.
python_minor="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
[ "$python_minor" = 3.14 ] || { echo "runtime Python is $python_minor, dbus_fast.whl is cp314: bump the wheel and immurok-wrapper's PYTHONPATH" >&2; exit 1; }
site="$extra_root/python-site-packages/python3.14"
if [ ! -d "$site/dbus_fast" ]; then
    [ -f dbus_fast.whl ] || { echo "missing extra-data: dbus_fast.whl" >&2; exit 1; }
    mkdir -p "$site"
    bsdtar -xf dbus_fast.whl -C "$site"
fi

if [ ! -x usr/bin/immurok-daemon ]; then
    [ -f immurok.deb ] || { echo "missing extra-data: immurok.deb" >&2; exit 1; }
    stage="$(mktemp -d)"
    cleanup() {
        [ -z "${stage:-}" ] || rm -rf "$stage"
    }
    trap cleanup EXIT HUP INT TERM

    # The .deb is an ar archive; data.tar.* may use gzip, xz or zstd upstream.
    bsdtar -xf immurok.deb -C "$stage"
    data_archive="$(find "$stage" -maxdepth 1 -type f -name 'data.tar.*' -print -quit)"
    [ -n "$data_archive" ] || { echo "missing data.tar.* in immurok.deb" >&2; exit 1; }
    bsdtar --no-same-owner -xpf "$data_archive" -C "$extra_root"

    rm -rf "$stage"
    stage=""
    trap - EXIT HUP INT TERM
fi

[ -x usr/bin/immurok-daemon ] || { echo "immurok daemon missing after unpack" >&2; exit 1; }
rm -f dbus_fast.whl immurok.deb
