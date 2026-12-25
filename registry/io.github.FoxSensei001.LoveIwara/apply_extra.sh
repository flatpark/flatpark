#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform.
# Upstream's Linux release is a zip that wraps one .tar.gz, which holds a
# relocatable Flutter bundle under bundle/: the i_iwara launcher next to lib/
# (Flutter engine, plugins, frame_interp/) and data/ (flutter_assets). The
# launcher finds lib/ through its $ORIGIN/lib RUNPATH, so the bundle is kept
# whole at a fixed path.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f loveiwara.zip ] || { echo "missing extra-data: loveiwara.zip" >&2; exit 1; }

# Exactly one tarball inside the zip; its name carries the version.
inner="$(bsdtar -tf loveiwara.zip | grep -E '\.tar\.gz$' || true)"
[ -n "$inner" ] && [ "$(printf '%s\n' "$inner" | wc -l)" -eq 1 ] || {
  echo "expected exactly one .tar.gz in loveiwara.zip, found: $inner" >&2; exit 1; }

rm -rf stage loveiwara
mkdir stage
# --no-same-owner: the tarball records the CI runner's uid/gid, and a
# system-wide install runs this as root with every capability dropped, so
# restoring owners would abort the unpack.
bsdtar -xOf loveiwara.zip "$inner" | bsdtar --no-same-owner -xzf - -C stage

[ -d stage/bundle ] || { echo "bundle/ missing in $inner" >&2; exit 1; }
# The launcher is the one executable at the top of bundle/ (i_iwara today).
set --
for f in stage/bundle/*; do
  [ -f "$f" ] && [ -x "$f" ] && set -- "$@" "$f"
done
[ "$#" -eq 1 ] || { echo "expected one launcher in bundle/, found $#" >&2; exit 1; }
bin="$(basename "$1")"
[ -f stage/bundle/lib/libapp.so ] || { echo "Flutter lib/ missing in bundle/" >&2; exit 1; }
[ -d stage/bundle/data/flutter_assets ] || { echo "flutter_assets missing in bundle/" >&2; exit 1; }

mv stage/bundle loveiwara
# A fixed launcher name for the wrapper, whatever upstream calls the binary.
[ "$bin" = loveiwara ] || ln -s "$bin" loveiwara/loveiwara
rm -rf stage loveiwara.zip

# FlatPark's prebuilt mpv-stack (see the manifest). Its archive has one
# top-level directory named after the stack, so it unpacks straight to
# mpv-stack/.
[ -f mpv-stack.tar.xz ] || { echo "missing extra-data: mpv-stack.tar.xz" >&2; exit 1; }
rm -rf mpv-stack
bsdtar --no-same-owner -xf mpv-stack.tar.xz
[ -e mpv-stack/lib/libmpv.so.2 ] || { echo "mpv-stack.tar.xz did not yield mpv-stack/lib/libmpv.so.2" >&2; exit 1; }
rm -f mpv-stack.tar.xz
