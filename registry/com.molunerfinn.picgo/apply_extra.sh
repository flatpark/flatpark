#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell
# supports it so a failure in either bsdtar cannot leave a partial install.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# PicGo's Linux build as an electron-builder .deb (one per arch, both pinned as
# picgo.deb): the whole Electron app sits in one directory under /opt (the
# launcher, resources/app.asar and app.asar.unpacked, the bundled
# ffmpeg/ANGLE/SwiftShader). Keep that directory at a stable path the wrapper
# execs: /app/extra/app.
#
# Neither the /opt directory nor the launcher name is written down here: pin
# refreshes are automated and both are upstream's to rename, so they are read
# from the .deb. The .deb has no /usr/bin link (its postinst makes one), so the
# launcher comes from the vendor's own desktop entry, Exec=/opt/PicGo/PicGo %U.
# A `launch` symlink beside it gives the wrapper a fixed entry point.
LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f picgo.deb ] || { echo "missing extra-data: picgo.deb" >&2; exit 1; }

rm -rf stage app
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's owner would abort it.
bsdtar -xOf picgo.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

count=$(find stage/opt -mindepth 1 -maxdepth 1 -type d | wc -l)
[ "$count" -eq 1 ] || { echo "expected exactly one directory under opt/, found $count" >&2; exit 1; }
appdir=$(find stage/opt -mindepth 1 -maxdepth 1 -type d)

desktop=$(find stage/usr/share/applications -name '*.desktop' | head -n 1)
[ -n "$desktop" ] || { echo "no .desktop in the .deb" >&2; exit 1; }
launcher=$(sed -n 's/^Exec=//p' "$desktop" | head -n 1 \
           | sed 's/ %[A-Za-z]*$//; s/^"//; s/"$//' | sed 's:.*/::')
[ -n "$launcher" ] || { echo "could not read the launcher name from $desktop" >&2; exit 1; }
[ -x "$appdir/$launcher" ] || { echo "launcher '$launcher' not executable in $appdir" >&2; exit 1; }
[ -f "$appdir/resources/app.asar" ] || { echo "resources/app.asar missing in $appdir" >&2; exit 1; }

mv "$appdir" app
# chrome-sandbox is unused under zypak; make sure no setuid bit is written by a
# system-wide install.
chmod -R a-s app
ln -sf "$launcher" app/launch
rm -rf stage picgo.deb
[ -x app/launch ] || { echo "launcher missing after staging" >&2; exit 1; }
