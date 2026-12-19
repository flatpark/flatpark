#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's
# Linux download is a .deb whose usr/lib/insync is a PyInstaller bundle: the
# insync executable with its own Python, PySide2/Qt 5 (with Qt WebEngine) and
# libraries beside it. That directory is all the app needs; it is kept whole at
# a fixed path for the wrapper. usr/share/icons is kept too, at
# /app/extra/share/icons: the tray and window icons are looked up there (see the
# wrapper). usr/bin/insync in the .deb is a two-line launcher (LC_TIME=C, then
# exec) that the manifest reproduces. The desktop entry, icon and metainfo come
# from the manifest: anything Flatpak exports can't come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f insync.deb ] || { echo "missing extra-data: insync.deb" >&2; exit 1; }

rm -rf stage insync share
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring an archive's owner would fail.
bsdtar -xOf insync.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# Fail here, not at launch, if a release moves the bundle.
[ -x stage/usr/lib/insync/insync ] || { echo "usr/lib/insync/insync missing from the .deb" >&2; exit 1; }
[ -x stage/usr/lib/insync/PySide2/Qt/libexec/QtWebEngineProcess ] \
    || { echo "QtWebEngineProcess missing from the .deb" >&2; exit 1; }
[ -f stage/usr/share/icons/hicolor/scalable/status/insync-normal.svg ] \
    || { echo "tray icons missing from the .deb" >&2; exit 1; }

mv stage/usr/lib/insync insync
mkdir share
mv stage/usr/share/icons share/icons
rm -rf stage insync.deb
