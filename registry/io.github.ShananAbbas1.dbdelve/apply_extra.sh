#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell supports
# it so a failure in either bsdtar process cannot leave a partial installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Sdk. Upstream's tarball is
# the portable install tree: one versioned top directory
# (dbdelve-<version>-linux-<arch>) holding the dbdelve executable, the ODBC
# bridge under plugins/odbc, the icon set, licences and the install.sh a native
# install runs. Rename it to the stable path the wrapper execs:
# /app/extra/dbdelve. The tree is kept whole and unmodified; the app finds its
# data through XDG variables and never reads a path beside the archive.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f dbdelve.tar.gz ] || { echo "missing extra-data: dbdelve.tar.gz" >&2; exit 1; }

rm -rf stage dbdelve
mkdir stage
# --no-same-owner is required because a system-wide apply_extra runs as root with
# every capability dropped and cannot restore archive ownership.
bsdtar --no-same-owner -xf dbdelve.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d)"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one top-level directory" >&2; exit 1; }
case "$(basename "$top")" in
  dbdelve-*-linux-*) ;;
  *) echo "unexpected top-level directory: $(basename "$top")" >&2; exit 1 ;;
esac
mv "$top" dbdelve
[ -x dbdelve/dbdelve ] || { echo "dbdelve binary not found in the tarball" >&2; exit 1; }
rm -rf stage dbdelve.tar.gz

# The bundled Noto faces come as the noto-fonts prebuilt stack (extra-data
# too). Unpacking it leaves them in /app/extra/noto-fonts/share/fonts, the
# directory fonts.conf lists.
[ -f noto-fonts.tar.xz ] || { echo "missing extra-data: noto-fonts.tar.xz" >&2; exit 1; }
rm -rf noto-fonts
bsdtar --no-same-owner -xf noto-fonts.tar.xz
rm -f noto-fonts.tar.xz
[ -s noto-fonts/share/fonts/NotoSansCJK-Regular.ttc ] || { echo "NotoSansCJK-Regular.ttc not found in noto-fonts.tar.xz" >&2; exit 1; }
