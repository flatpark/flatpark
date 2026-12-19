#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The tarball is
# upstream's portable Linux build: one top directory (MarkVerse-linux today)
# holding the self-contained markverse binary (themes, fonts and icons are
# embedded), its icon, a desktop entry and the licences. The whole directory is
# kept at /app/extra/markverse so the wrapper execs a fixed path across
# updates.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# build time: extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f markverse.tar.gz ] || { echo "missing extra-data: markverse.tar.gz" >&2; exit 1; }

rm -rf stage markverse
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid (1001) would abort it.
bsdtar --no-same-owner -xf markverse.tar.gz -C stage

# Don't trust the top directory's name; there must be exactly one.
top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ -n "$top" ] && [ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || {
  echo "expected exactly one top-level directory in markverse.tar.gz" >&2
  exit 1
}
mv "$top" markverse
[ -x markverse/markverse ] || { echo "markverse binary not found in the tarball" >&2; exit 1; }
rm -rf stage markverse.tar.gz

# The bundled Noto faces come as the noto-fonts prebuilt stack (extra-data
# too). Unpacking it leaves them in /app/extra/noto-fonts/share/fonts, the
# directory /app/etc/fonts/fonts.conf adds.
[ -f noto-fonts.tar.xz ] || { echo "missing extra-data: noto-fonts.tar.xz" >&2; exit 1; }
rm -rf noto-fonts
bsdtar --no-same-owner -xf noto-fonts.tar.xz
rm -f noto-fonts.tar.xz
[ -s noto-fonts/share/fonts/NotoSansCJK-Regular.ttc ] || { echo "NotoSansCJK-Regular.ttc not found in noto-fonts.tar.xz" >&2; exit 1; }
