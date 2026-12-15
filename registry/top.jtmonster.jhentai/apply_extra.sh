#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform.
# Upstream's .deb carries a relocatable Flutter bundle under opt/jhentai: the
# launcher next to lib/ (libflutter_linux_gtk.so, libapp.so, plugins) and
# data/ (flutter_assets, icudtl.dat). The launcher finds lib/ through its
# $ORIGIN/lib RUNPATH, so the directory is kept whole at a fixed path.
# The .deb's postinst only symlinks /usr/bin/jhentai and refreshes the MIME and
# desktop databases; none of that is needed here. Its one Depends,
# libwebkit2gtk-4.1-0, is in the GNOME runtime.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f jhentai.deb ] || { echo "missing extra-data: jhentai.deb" >&2; exit 1; }

rm -rf stage jhentai
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring recorded owners would abort the unpack.
bsdtar -xOf jhentai.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# Read the bundle directory and launcher name from the .deb's own desktop
# entry (Exec=) and opt/ tree instead of hardcoding them, and fail if either
# is ambiguous.
set -- stage/opt/*/
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "expected exactly one directory under opt/ in the .deb" >&2; exit 1; }
bundle="${1%/}"
bin="$(basename "$bundle")"
[ -f "$bundle/$bin" ] || { echo "launcher $bin not found in $bundle" >&2; exit 1; }
[ -d "$bundle/lib" ] && [ -f "$bundle/lib/libapp.so" ] || { echo "Flutter lib/ missing in $bundle" >&2; exit 1; }
[ -d "$bundle/data/flutter_assets" ] || { echo "flutter_assets missing in $bundle" >&2; exit 1; }

mv "$bundle" jhentai
# A fixed launcher name for the wrapper, whatever upstream calls the binary.
[ "$bin" = jhentai ] || ln -s "$bin" jhentai/jhentai
chmod 755 jhentai/jhentai
rm -rf stage jhentai.deb
