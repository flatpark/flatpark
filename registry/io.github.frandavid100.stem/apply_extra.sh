#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The payload is
# upstream's `Stem-<version>-flatpark-<arch>.tar.xz`: the /app tree out of
# their own Stem .flatpak bundle, published as a release asset for this
# package. Contents sit at the archive root: bin/stem, and share/ with the
# app's own action icons. The translations are inside the binary. No GTK:
# GTK 4, libadwaita, glib, cairo and pango come from this runtime.
#
# Stage it whole at a stable path the wrapper execs: /app/extra/stem. The
# desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time: anything Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f stem-app.tar.xz ] || { echo "missing extra-data: stem-app.tar.xz" >&2; exit 1; }

rm -rf stem
mkdir stem
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the recorded uid/gid would fail.
bsdtar --no-same-owner -xf stem-app.tar.xz -C stem

# Which file is the launcher? The tree's own desktop entry says so in its Exec
# line; reading it here keeps an automated pin refresh from shipping an app
# nobody can start if upstream ever renames it.
desktop="$(set -- stem/share/applications/*.desktop; echo "$1")"
[ -f "$desktop" ] || { echo "no desktop entry in the app tree to read the launcher from" >&2; exit 1; }
launcher="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$desktop" | head -n1)"
[ -n "$launcher" ] || { echo "no Exec= in $desktop" >&2; exit 1; }
[ -x "stem/bin/$launcher" ] || { echo "launcher '$launcher' from the desktop entry is not executable in the app tree" >&2; exit 1; }
# Beside the tree, not inside it: the upstream tree stays exactly as shipped.
printf '%s\n' "$launcher" > launcher

# Without its own icons the toolbar shows broken-image placeholders.
[ -d stem/share/icons/hicolor ] || { echo "share/icons missing from the app tree" >&2; exit 1; }

rm -f stem-app.tar.xz
