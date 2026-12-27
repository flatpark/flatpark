#!/bin/sh
set -eu
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f openidea.deb ] || { echo "missing extra-data: openidea.deb" >&2; exit 1; }
rm -rf stage openidea
mkdir stage
# Match system installs, which unpack as root with no capabilities.
bsdtar -xOf openidea.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
# The upstream desktop entry identifies the executable across release renames.
# Only its first Exec= line: the [Desktop Action] groups after it (New Window,
# since 0.1.60) carry Exec= lines of their own.
set -- stage/usr/share/applications/*.desktop
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "expected one upstream desktop entry" >&2; exit 1; }
launcher="$(sed -n '/^Exec=/{s/^Exec=\([^ %]*\).*/\1/p;q;}' "$1")"
case "$launcher" in ''|*/*) echo "unexpected upstream launcher: $launcher" >&2; exit 1 ;; esac
[ -x "stage/usr/bin/$launcher" ] || { echo "OpenIDEA executable missing: $launcher" >&2; exit 1; }
mkdir openidea
mv stage/usr openidea/usr
# Tauri uses the executable name as its Linux window class.
ln -s "usr/bin/$launcher" openidea/ai.l0ng.openidea
rm -rf stage openidea.deb

