#!/bin/sh
set -eu

# Unpack the official Debian package offline. Its desktop entry identifies the
# Electron executable and its directory under /opt.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f paintdotjs.deb ] || { echo "missing extra-data: paintdotjs.deb" >&2; exit 1; }
rm -rf stage paintdotjs launcher
mkdir stage
bsdtar -xOf paintdotjs.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# Require one desktop entry and one absolute /opt executable, failing closed if
# the package layout changes in a future release.
set -- stage/usr/share/applications/*.desktop
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo "expected one desktop entry" >&2; exit 1; }
[ "$(grep -c '^Exec=' "$1")" -eq 1 ] || { echo "expected one desktop Exec" >&2; exit 1; }
execs="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$1")"
case "$execs" in
    /opt/*/*) ;;
    *) echo "unexpected desktop Exec: $execs" >&2; exit 1 ;;
esac
case "$execs" in *'..'*) echo "invalid desktop Exec" >&2; exit 1 ;; esac
appdir="stage$(dirname "$execs")"
launcher="$(basename "$execs")"
[ -x "$appdir/$launcher" ] && [ -f "$appdir/resources/app.asar" ] || { echo "Debian app or launcher missing" >&2; exit 1; }
mv "$appdir" paintdotjs
chmod -R a-s paintdotjs
printf '%s\n' "$launcher" > launcher
rm -rf stage paintdotjs.deb
