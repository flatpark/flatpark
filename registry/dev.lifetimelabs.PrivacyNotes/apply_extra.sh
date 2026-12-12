#!/bin/sh
set -eu

# The unpack below pipes one archive into another, and a plain `set -e` only
# sees the exit status of the pipeline's LAST command; a first-stage failure
# part-way through would hand the second stage a truncated stream, which can
# still exit 0 and leave a partial tree. Flatpak verifies the extra-data
# digests before this script runs, so a corrupt download cannot get here, but
# a full disk mid-unpack can. /bin/sh is bash in org.gnome.Platform; the
# subshell probe keeps this a no-op rather than a hard failure on a shell
# without pipefail.
# shellcheck disable=SC3040
(set -o pipefail) 2>/dev/null && set -o pipefail || true

# Runs offline at install time inside org.gnome.Platform. Upstream ships
# PrivacyNotes for Linux as a Tauri build in a plain FHS .deb: the binary at
# usr/bin/privacynotes, its JS helper at usr/lib/PrivacyNotes/pn.mjs, plus
# desktop entries, icons and AppStream data. The binary links WebKitGTK 4.1,
# GTK 3 and libsoup 3 from the GNOME 51 runtime, and dlopens the tray's
# libayatana-appindicator, which the manifest's prebuilt ayatana stack
# supplies in /app/lib. The helper is spawned with `node` from PATH; the
# manifest's node module copies the SDK extension's Node 22 into
# /app/lib/node and the wrapper puts it first on PATH.
#
# Tauri looks for its resources next to the executable (../lib/PrivacyNotes),
# so the whole usr tree is kept whole at /app/extra/privacynotes/usr. The
# desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time — extra-data is fetched later on the user's machine, so
# anything Flatpak must export cannot come from here.

LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

deb="privacynotes.deb"
[ -f "$deb" ] || { echo "missing extra-data: $deb" >&2; exit 1; }

# The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb
# ar container directly; pipe its data member into a second bsdtar to unpack
# the tree (the inner data.tar compression is auto-detected).
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
rm -rf privacynotes stage
mkdir stage
bsdtar -xOf "$deb" 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -d stage/usr ] || { echo "no usr tree in the .deb" >&2; exit 1; }

# The launcher name is read out of the .deb's own desktop entry rather than
# hardcoded, so an upstream rename fails this check instead of shipping a
# pin nobody can install. The first token of Exec may be a quoted path
# containing spaces, which a plain awk split would break; handle the quoted
# form first.
desktop="$(ls stage/usr/share/applications/*.desktop 2>/dev/null | grep -v url-handler | head -n 1 || true)"
[ -n "$desktop" ] || { echo "no desktop entry found in .deb" >&2; exit 1; }
exec_line="$(sed -n 's/^Exec=//p' "$desktop" | head -n 1)"
case "$exec_line" in
  '"'*)
    app_path="$(printf '%s\n' "$exec_line" | sed -n 's/^"\([^"]*\)".*/\1/p')"
    ;;
  *)
    app_path="$(printf '%s\n' "$exec_line" | awk '{print $1}')"
    ;;
esac
launcher="$(basename "$app_path")"

[ -n "$launcher" ] && [ -x "stage/usr/bin/$launcher" ] \
    || { echo "binary not found in .deb: usr/bin/$launcher" >&2; exit 1; }
mkdir privacynotes
mv stage/usr privacynotes/usr
rm -rf stage "$deb"
[ -x "privacynotes/usr/bin/$launcher" ] \
    || { echo "binary missing after stage" >&2; exit 1; }
printf '%s\n' "$launcher" > launcher
