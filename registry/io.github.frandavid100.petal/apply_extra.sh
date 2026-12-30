#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The payload is
# upstream's `Petal-<version>-flatpark-<arch>.tar.xz`: the /app tree out of the
# same build that produces their own Petal .flatpak bundle, published as a
# release asset for this package. Contents sit at the archive root: bin/petal,
# and share/ with the bundled fonts, Spanish Hunspell dictionaries, the app's
# own action icons and the licences.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time: extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f petal-app.tar.xz ] || { echo "missing extra-data: petal-app.tar.xz" >&2; exit 1; }

rm -rf petal
mkdir petal
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's recorded uid/gid
# would fail and abort the unpack.
bsdtar --no-same-owner -xf petal-app.tar.xz -C petal

# The tree's own desktop entry names the launcher, so an upstream rename cannot
# ship an app nobody can start.
desktop="$(set -- petal/share/applications/*.desktop; echo "$1")"
[ -f "$desktop" ] || { echo "no desktop entry in the app tree to read the launcher from" >&2; exit 1; }
launcher="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$desktop" | head -n1)"
[ -n "$launcher" ] || { echo "no Exec= in $desktop" >&2; exit 1; }
[ -x "petal/bin/$launcher" ] || { echo "launcher '$launcher' from the desktop entry is not executable in the app tree" >&2; exit 1; }
# Beside the tree, not inside it: the upstream tree stays exactly as shipped.
printf '%s\n' "$launcher" > launcher

# The manifest points fontconfig and the spelling checker at these.
[ -d petal/share/fonts ] || { echo "share/fonts missing from the app tree" >&2; exit 1; }
[ -d petal/share/hunspell ] || { echo "share/hunspell missing from the app tree" >&2; exit 1; }

rm -f petal-app.tar.xz
