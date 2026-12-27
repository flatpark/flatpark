#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# the Linux client as an electron-builder .deb with the whole app under
# /opt/<productName> (the Electron launcher, resources/app.asar, the bundled
# ClamAV, the Go fuse-daemon and mail-bridge under resources/). Keep that
# directory, as shipped, at a stable path the wrapper execs: /app/extra/internxt.
# The desktop file, icon and metainfo come from the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f internxt.deb ] || { echo "missing extra-data: internxt.deb" >&2; exit 1; }

rm -rf stage internxt launcher
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf internxt.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The .deb has no /usr/bin link (its postinst makes one), so the launcher comes
# from its own desktop entry: the main Exec= line, e.g.
# "Exec=/opt/Internxt/internxt %U". Read rather than hardcoded, so an upstream
# rename of the product or binary fails here instead of shipping a broken app.
desktop="$(ls stage/usr/share/applications/*.desktop 2>/dev/null | head -n1)"
[ -n "$desktop" ] || { echo "no desktop entry in the .deb" >&2; exit 1; }
exec_path="$(awk '/^\[/{main=($0=="[Desktop Entry]")} main && /^Exec=/{sub(/^Exec=/,""); print $1; exit}' "$desktop")"
case "$exec_path" in
    /opt/*/*) ;;
    *) echo "unexpected Exec= in the .deb's desktop entry: $exec_path" >&2; exit 1 ;;
esac
appdir="stage$(dirname "$exec_path")"
launcher="$(basename "$exec_path")"
[ -x "$appdir/$launcher" ] || { echo "launcher $exec_path not found in the .deb" >&2; exit 1; }
[ -f "$appdir/resources/app.asar" ] || { echo "resources/app.asar missing in the .deb" >&2; exit 1; }
[ -x "$appdir/resources/dist/fuse-daemon" ] || { echo "resources/dist/fuse-daemon missing in the .deb" >&2; exit 1; }

mv "$appdir" internxt
# The .deb's postinst may mark chrome-sandbox setuid; zypak replaces it, and a
# system install must not leave a setuid file behind.
chmod -R a-s internxt
printf '%s\n' "$launcher" > launcher
rm -rf stage internxt.deb
[ -x "internxt/$launcher" ] || { echo "Internxt launcher missing after staging" >&2; exit 1; }
