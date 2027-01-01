#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell supports
# it so a failure in either bsdtar process cannot leave a partial installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships an
# electron-builder .deb whose payload is one directory under /opt holding the
# Electron app (the launcher binary, app.asar, libffmpeg.so, ANGLE/SwiftShader).
# Keep that directory at a stable path the wrapper execs: /app/extra/app.
#
# Neither the directory name nor the launcher name is written down here: pin
# refreshes are automated, and both are names upstream can change between
# releases, so they are read out of the artifact instead. The .deb's own .desktop Exec line is the
# authoritative launcher name; a `launch` symlink next to it gives the wrapper a
# fixed entry point.
LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

rm -rf stage app appimage-tools

if [ -f app.deb ]; then
  # The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb ar
  # container; pipe its data member into a second bsdtar for the inner archive.
  mkdir stage
  # --no-same-owner is required because a system-wide apply_extra runs as root with
  # every capability dropped and cannot restore archive ownership.
  bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

  # Exactly one application directory is expected under /opt.
  count=$(find stage/opt -mindepth 1 -maxdepth 1 -type d | wc -l)
  [ "$count" -eq 1 ] || {
    echo "expected exactly one directory under opt/, found $count" >&2
    exit 1
  }
  appdir=$(find stage/opt -mindepth 1 -maxdepth 1 -type d)

  # Read the launcher name from the vendor's own desktop entry:
  #   Exec="/opt/<App Dir>/<launcher>" %U
  desktop=$(find stage/usr/share/applications -name '*.desktop' | head -n 1)
  [ -n "$desktop" ] || { echo "no .desktop in .deb" >&2; exit 1; }
  launcher=$(sed -n 's/^Exec=//p' "$desktop" | head -n 1 \
             | sed 's/ %[A-Za-z]*$//; s/^"//; s/"$//' | sed 's:.*/::')
  [ -n "$launcher" ] || { echo "could not read launcher name from $desktop" >&2; exit 1; }
  [ -x "$appdir/$launcher" ] || {
    echo "launcher '$launcher' not executable in $appdir" >&2
    exit 1
  }

  mv "$appdir" app
  rm -rf stage app.deb
elif [ -f app.AppImage ]; then
  # Upstream ships ARM64 only as an electron-builder AppImage.
  [ -f appimage-tools.tar.xz ] || {
    echo "missing extra-data: appimage-tools.tar.xz" >&2
    exit 1
  }
  bsdtar --no-same-owner -xf appimage-tools.tar.xz
  tools="$extra_root/appimage-tools/bin"
  [ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }
  offset="$("$tools/appimage-offset" app.AppImage)"
  case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
  esac
  "$tools/unsquashfs" -q -no-xattrs -o "$offset" -d app app.AppImage >/dev/null
  [ -f app/AppRun ] || { echo "AppRun missing from AppImage" >&2; exit 1; }
  name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' app/AppRun | head -n1)"
  [ -n "$name" ] || { echo "could not read launcher name from AppRun" >&2; exit 1; }
  if [ -x "app/$name.bin" ]; then
    launcher="$name.bin"
  elif [ -x "app/$name" ]; then
    launcher="$name"
  else
    echo "launcher '$name' from AppRun not executable in app/" >&2
    exit 1
  fi
  rm -rf app.AppImage appimage-tools.tar.xz appimage-tools
else
  echo "missing extra-data: app.deb or app.AppImage" >&2
  exit 1
fi

ln -sf "$launcher" app/launch
[ -x app/launch ] || { echo "launcher missing after stage" >&2; exit 1; }
