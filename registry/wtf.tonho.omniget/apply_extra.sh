#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell supports
# it so a failure in either bsdtar process cannot leave a partial installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.gnome.Platform.
#
# omniget.deb is upstream's Tauri package: usr/bin/omniget plus its helpers
# (omniget-worker, omniget-hook) and a resource tree under usr/lib/omniget. The
# usr tree is kept whole because Tauri looks for its resources at
# <exe dir>/../lib/<name>. A symlink named after the app id gives the wrapper a
# fixed entry point and makes the window class match the desktop entry.
#
# yt-dlp.zip and deno.zip are the official yt-dlp onedir build and Deno, the
# JavaScript runtime yt-dlp uses for YouTube. In a Flatpak OmniGet downloads
# neither itself and looks for them on PATH, which the wrapper sets.
LC_ALL=C
export LC_ALL

cd "${EXTRA_ROOT:-/app/extra}"

for f in omniget.deb yt-dlp.zip deno.zip; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

rm -rf stage omniget yt-dlp deno
mkdir -p stage/omniget stage/yt-dlp stage/deno

# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf omniget.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage/omniget
desktop=$(find stage/omniget/usr/share/applications -name '*.desktop' | head -n 1)
[ -n "$desktop" ] || { echo "no .desktop in omniget.deb" >&2; exit 1; }
binary=$(sed -n '/^\[Desktop Entry\]/,/^\[/s/^Exec=//p' "$desktop" | head -n 1 | sed 's/ %[A-Za-z]*$//; s:.*/::')
[ -n "$binary" ] && [ -x "stage/omniget/usr/bin/$binary" ] || {
    echo "launcher '$binary' from $desktop not found in usr/bin" >&2
    exit 1
}
[ -d stage/omniget/usr/lib/omniget ] || { echo "usr/lib/omniget missing in omniget.deb" >&2; exit 1; }
ln -s "$binary" stage/omniget/usr/bin/wtf.tonho.omniget

# Keep the official yt-dlp onedir bundle whole, including its Python and EJS
# modules. Each arch names its launcher differently; require exactly one.
bsdtar --no-same-owner -xf yt-dlp.zip -C stage/yt-dlp
launcher=""
for candidate in stage/yt-dlp/yt-dlp*; do
    [ -f "$candidate" ] || continue
    [ -z "$launcher" ] || { echo "multiple yt-dlp launchers" >&2; exit 1; }
    launcher="$candidate"
done
[ -n "$launcher" ] || { echo "yt-dlp launcher missing" >&2; exit 1; }
[ -d stage/yt-dlp/_internal ] || { echo "yt-dlp bundled runtime missing" >&2; exit 1; }
chmod 0755 "$launcher"
# OmniGet runs `yt-dlp` from PATH; give the launcher that name.
[ "$(basename "$launcher")" = yt-dlp ] || ln -s "$(basename "$launcher")" stage/yt-dlp/yt-dlp

bsdtar --no-same-owner -xf deno.zip -C stage/deno
[ -f stage/deno/deno ] || { echo "Deno launcher missing" >&2; exit 1; }
chmod 0755 stage/deno/deno

mv stage/omniget omniget
mv stage/yt-dlp yt-dlp
mv stage/deno deno
rm -rf stage omniget.deb yt-dlp.zip deno.zip
