#!/bin/sh
set -eu

# Runs offline at install time, when /app is read-only and the extra-data
# payload has just been materialized in the writable /app/extra. Stages it
# into a self-contained app tree there:
#   1. standalone CPython 3.11 -> extra/python (the runtime ships no Python)
#   2. dbus-fast wheel       -> extra/python/.../site-packages
#   3. upstream deb          -> unpacked data.tar.gz under extra/
# The /app/bin PATH symlinks into extra/ are created at build time (links
# need no target); the daemon spawns the BLE helper via `python3` from PATH
# and looks for it next to its own binary, which the deb keeps side by side
# in extra/usr/bin.
#
# Idempotent: already-staged artifacts are left alone on re-runs.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

arch="$(uname -m)"
case "$arch" in
    x86_64)  py=cpython-3.11.18+20261201-x86_64-unknown-linux-gnu-install_only.tar.gz ;;
    aarch64) py=cpython-3.11.18+20261201-aarch64-unknown-linux-gnu-install_only.tar.gz ;;
    *) echo "unsupported arch: $arch" >&2; exit 1 ;;
esac

# 1) CPython. --no-same-owner: a system-wide install runs apply_extra as root
# with every capability dropped, so restoring the archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
if [ ! -x python/bin/python3 ]; then
    [ -f "$py" ] || { echo "missing extra-data: $py" >&2; exit 1; }
    stage="$(mktemp -d)"
    tar --no-same-owner -xzf "$py" -C "$stage"
    mv "$stage/python" python
    rm -rf "$stage"
fi

# 2) dbus-fast into site-packages (wheel = zip; bsdtar reads it natively).
site="python/lib/python3.11/site-packages"
if [ ! -d "$site/dbus_fast" ]; then
    wheel="$(ls dbus_fast-5.2.0-cp311-*.whl 2>/dev/null || true)"
    [ -n "$wheel" ] || { echo "missing extra-data: dbus_fast wheel" >&2; exit 1; }
    mkdir -p "$site"
    bsdtar -xf "$wheel" -C "$site"
fi

# 3) The upstream deb: ar container -> data.tar.gz -> extra/.
if [ ! -x usr/bin/immurok-daemon ]; then
    deb="$(ls immurok_*.deb 2>/dev/null || true)"
    [ -n "$deb" ] || { echo "missing extra-data: immurok deb" >&2; exit 1; }
    stage="$(mktemp -d)"
    bsdtar -xf "$deb" -C "$stage"
    tar --no-same-owner -xzf "$stage/data.tar.gz" -C "$extra_root"
    rm -rf "$stage"
fi
