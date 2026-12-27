#!/bin/sh
set -eu

# A first-stage failure in the unpack pipeline must not leave a partial tree.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time. Lark's .deb keeps the whole application under
# opt/bytedance/lark: the `lark` binary, its shared libraries and resources,
# and a bash launcher script. Keep that directory at /app/extra/lark, the path
# the wrapper runs. Nothing from the .deb's maintainer scripts is needed: they
# register icons and a desktop entry, which the manifest ships at build time.

LC_ALL=C
export LC_ALL

cd "${EXTRA_ROOT:-/app/extra}"

deb=lark.deb
[ -f "$deb" ] || { echo "missing extra-data: $deb" >&2; exit 1; }

rm -rf stage lark
mkdir stage
# bsdtar reads the .deb's ar container; --no-same-owner because a system-wide
# install runs this as root with every capability dropped.
bsdtar -xOf "$deb" 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# Read the application directory from the .deb's own desktop entry
# (Exec=/usr/bin/bytedance-lark-stable %U, a symlink to the launcher script in
# the application directory) instead of hardcoding it.
desktop="$(ls stage/usr/share/applications/*.desktop 2>/dev/null | head -n 1 || true)"
[ -n "$desktop" ] || { echo "no desktop entry in .deb" >&2; exit 1; }
exec_path="$(sed -n '/^\[Desktop Entry\]/,/^\[/s/^Exec=\([^ ]*\).*/\1/p' "$desktop" | head -n 1)"
[ -n "$exec_path" ] && [ -L "stage$exec_path" ] || { echo "unexpected Exec in .deb: $exec_path" >&2; exit 1; }
script="$(readlink "stage$exec_path")"
app_dir="$(dirname "$script")"
[ -x "stage$app_dir/lark" ] || { echo "lark binary not found in .deb under $app_dir" >&2; exit 1; }

mv "stage$app_dir" lark
rm -rf stage "$deb"

# Clear any setuid bit so a system-wide install never writes one; Chromium's
# sandbox goes through zypak here.
chmod -R a-s lark
