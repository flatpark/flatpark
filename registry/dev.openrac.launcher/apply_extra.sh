#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell supports
# it so a failure in either bsdtar process cannot leave a partial installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.gnome.Platform. Upstream's Tauri .deb
# is a plain FHS tree: the launcher under usr/bin, and its resource tree under
# usr/lib/<product name> ("OpenRAC Launcher"), which carries the game ports
# built for Linux, the set-up and level tools, and the Python that runs them.
#
# The usr tree is staged whole, because Tauri finds that resource tree relative
# to the executable (<exe dir>/../lib/<product name>). The launcher's name is
# read from the vendor's own .desktop Exec line, and a symlink named after the
# app id gives the wrapper a fixed entry point. Its name is also the program
# name, so the X11 window class matches the Wayland app id
# (tauri.conf.json's enableGTKAppId) and the desktop entry's StartupWMClass.
LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f app.deb ] || { echo "missing extra-data: app.deb" >&2; exit 1; }

rm -rf stage openrac
mkdir stage
# The Platform runtime has no ar/dpkg; bsdtar reads the .deb's ar container.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

desktop=$(find stage/usr/share/applications -name '*.desktop' | head -n 1)
[ -n "$desktop" ] || { echo "no .desktop in .deb" >&2; exit 1; }
binary=$(sed -n 's/^Exec=//p' "$desktop" | head -n 1 | sed 's/ .*$//; s:.*/::')
[ -n "$binary" ] && [ -x "stage/usr/bin/$binary" ] || {
  echo "launcher '$binary' from $desktop not found in usr/bin" >&2
  exit 1
}
# The bundled copy of OpenRAC the launcher plays from; without it the launcher
# would look for a source checkout instead.
[ -n "$(find stage/usr/lib -mindepth 3 -maxdepth 3 -type f -path '*/openrac/STANDALONE')" ] || {
  echo "no bundled OpenRAC copy (usr/lib/*/openrac) in .deb" >&2
  exit 1
}

mkdir openrac
mv stage/usr openrac/usr
# Desktop entry, icons and metainfo are the package's own, written at build time.
rm -rf openrac/usr/share
ln -s "$binary" openrac/usr/bin/dev.openrac.launcher
rm -rf stage app.deb
