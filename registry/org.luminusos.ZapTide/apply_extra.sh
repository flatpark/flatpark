#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The upstream release
# tarball holds one versioned directory (zaptide-v<ver>-<arch>-linux-gnu/) with
# the native zaptide binary, data/ (with data/po/ translations since 1.1.0) and licenses/zaptide/.
# Unpack to a stable path so the wrapper works across updates, keep the license
# notices intact, and compile the shipped .po catalogues with msgfmt.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f zaptide.tar.gz ] || { echo "missing extra-data: zaptide.tar.gz" >&2; exit 1; }

rm -rf stage zaptide share
mkdir stage

# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring an archive's uid/gid aborts the unpack.
bsdtar --no-same-owner -xf zaptide.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] && [ -n "$top" ] || {
  echo "expected one top-level directory in zaptide.tar.gz" >&2
  exit 1
}

mv "$top" zaptide

[ -x zaptide/zaptide ] || { echo "zaptide binary not found in tarball" >&2; exit 1; }

# Upstream renamed the Flatpak ID once, dev.luminusos.ZapTide to
# org.luminusos.ZapTide in 1.0.0 (luminusOS/zaptide#234). Fail the unpack if the
# desktop entry ID changes again, so an automated pin refresh does not ship a
# renamed build under this ID.
[ -f zaptide/data/org.luminusos.ZapTide.desktop ] || {
  echo "expected data/org.luminusos.ZapTide.desktop in tarball (app ID may have changed)" >&2
  exit 1
}

# Compile gettext message catalogues from the tarball's po tree so upstream
# translations are picked up automatically on every update. Upstream moved it
# from po/ to data/po/ in 1.1.0 (luminusOS/zaptide#424); fail the unpack if it
# moves again rather than silently ship an untranslated app.
podir=
for d in zaptide/data/po zaptide/po; do
  [ -f "$d/LINGUAS" ] && { podir="$d"; break; }
done
[ -n "$podir" ] || { echo "po/LINGUAS not found in tarball (translations moved?)" >&2; exit 1; }
for lang in $(sed 's/#.*//' "$podir/LINGUAS"); do
  po="$podir/$lang.po"
  [ -f "$po" ] || { echo "missing translation file listed in LINGUAS: $po" >&2; exit 1; }
  mkdir -p "share/locale/$lang/LC_MESSAGES"
  msgfmt -o "share/locale/$lang/LC_MESSAGES/zaptide.mo" "$po"
done

rm -rf stage zaptide.tar.gz
