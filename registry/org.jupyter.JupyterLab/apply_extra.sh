#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# its Linux build as an electron-builder .deb with the whole app under
# /opt/JupyterLab: the Chromium launcher, resources/app.asar and
# resources/env_installer/jlab_server.tar.gz, the conda-pack Python environment
# the app unpacks into its data directory on first launch. Keep that directory
# at a stable path the wrapper execs: /app/extra/jupyterlab. The desktop file,
# icon and metainfo come from the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f jupyterlab.deb ] || { echo "missing extra-data: jupyterlab.deb" >&2; exit 1; }

rm -rf stage jupyterlab launcher
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf jupyterlab.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The launcher's path comes from the .deb's own desktop entry (the main Exec=
# line, not a [Desktop Action] one): Exec=/opt/JupyterLab/jupyterlab-desktop %U.
# The .deb has no /usr/bin link (postinst makes it), so this is the authority;
# reading it rather than hardcoding survives an upstream rename.
desktop=""
for f in stage/usr/share/applications/*.desktop; do
    [ -f "$f" ] || continue
    [ -z "$desktop" ] || { echo "more than one desktop entry in the .deb" >&2; exit 1; }
    desktop="$f"
done
[ -n "$desktop" ] || { echo "no desktop entry in the .deb" >&2; exit 1; }
exe="$(awk '/^\[/{main=($0=="[Desktop Entry]")} main && /^Exec=/{sub(/^Exec=/,""); print $1; exit}' "$desktop")"
case "$exe" in
    /*) ;;
    *) echo "unexpected Exec= in $desktop: $exe" >&2; exit 1 ;;
esac
appdir="stage$(dirname "$exe")"
launcher="$(basename "$exe")"
[ -x "$appdir/$launcher" ] || { echo "launcher $exe from the desktop entry not found in .deb" >&2; exit 1; }
[ -f "$appdir/resources/app.asar" ] || { echo "resources/app.asar missing in $appdir" >&2; exit 1; }
[ -f "$appdir/resources/env_installer/jlab_server.tar.gz" ] || { echo "bundled Python environment missing in $appdir" >&2; exit 1; }

mv "$appdir" jupyterlab
# Debian packages record chrome-sandbox setuid; zypak replaces it, and a system
# install must not write a setuid file.
chmod -R a-s jupyterlab
# The wrapper reads the launcher's name from here; it sits beside the app tree
# so the tree stays as shipped.
printf '%s\n' "$launcher" > launcher
rm -rf stage jupyterlab.deb
[ -x "jupyterlab/$launcher" ] || { echo "JupyterLab launcher missing after stage" >&2; exit 1; }
