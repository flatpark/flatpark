#!/bin/sh
set -eu

# Extract the official Debian package offline. Its desktop entry identifies
# the executable inside the bundled Electron application tree.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"
[ -f app.deb ] || { echo 'missing extra-data: app.deb' >&2; exit 1; }
rm -rf stage app launcher
mkdir stage
bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

set -- stage/usr/share/applications/*.desktop
[ "$#" -eq 1 ] && [ -f "$1" ] || { echo 'expected one desktop entry' >&2; exit 1; }
exec_path="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$1")"
case "$exec_path" in
    /opt/*/*) ;;
    *) echo "invalid executable path in desktop entry: $exec_path" >&2; exit 1 ;;
esac
case "$exec_path" in
    *'..'*|*'//'*) echo "unsafe executable path: $exec_path" >&2; exit 1 ;;
esac
appdir="stage$(dirname "$exec_path")"
name="$(basename "$exec_path")"
[ -x "$appdir/$name" ] && [ -f "$appdir/resources/app.asar" ] || {
    echo 'desktop executable or Electron resources missing' >&2; exit 1;
}
mv "$appdir" app
chmod -R a-s app
printf '%s\n' "$name" > launcher
rm -rf stage app.deb
