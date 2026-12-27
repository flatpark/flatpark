#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream ships Hydra's
# Linux build as a .deb with the whole app under /opt/hydra-neo: the native
# launcher (Rust and GPUI), its FFmpeg libraries in lib/, the torrent and Vulkan
# overlay libraries, and the tools Hydra runs itself (umu-run, legendary, 7zzs,
# the Wine helpers). Keep that directory, unmodified, at /app/extra/hydra.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f hydra.deb ] || { echo "missing extra-data: hydra.deb" >&2; exit 1; }

# The Noto Sans CJK fallback from the noto-fonts prebuilt stack, in
# /app/extra/noto-fonts/share/fonts, which /app/etc/fonts/fonts.conf lists.
[ -f noto-fonts.tar.xz ] || { echo "missing extra-data: noto-fonts.tar.xz" >&2; exit 1; }
rm -rf noto-fonts
bsdtar --no-same-owner -xf noto-fonts.tar.xz
rm -f noto-fonts.tar.xz
[ -s noto-fonts/share/fonts/NotoSansCJK-Regular.ttc ] || { echo "NotoSansCJK-Regular.ttc not found in noto-fonts.tar.xz" >&2; exit 1; }

rm -rf stage hydra launcher
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf hydra.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The .deb's own desktop entry names the launcher (Exec=/opt/hydra-neo/hydra
# %U); read the app directory and the launcher name from it rather than
# hardcoding either, so an upstream rename fails here instead of shipping an
# app that can't start.
desktop="$(ls stage/usr/share/applications/*.desktop 2>/dev/null | head -n1)"
[ -n "$desktop" ] || { echo "no desktop entry in hydra.deb" >&2; exit 1; }
exe="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$desktop" | head -n1)"
case "$exe" in
  /opt/*/*) ;;
  *) echo "unexpected Exec= in the .deb's desktop entry: $exe" >&2; exit 1 ;;
esac
appdir="stage$(dirname "$exe")"
launcher="$(basename "$exe")"
[ -x "$appdir/$launcher" ] || { echo "launcher $exe not found in hydra.deb" >&2; exit 1; }
# The launcher links the torrent library next to it; a .deb without it is a
# layout this package doesn't know.
[ -f "$appdir/libhydra_torrent_bridge.so" ] || { echo "libhydra_torrent_bridge.so missing in hydra.deb" >&2; exit 1; }

mv "$appdir" hydra
# A system-wide install must never write a setuid bit.
chmod -R a-s hydra
printf '%s\n' "$launcher" > launcher
rm -rf stage hydra.deb
