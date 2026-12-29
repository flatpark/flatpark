#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Unpack the
# official Open Suite AppImage, which carries the Java 25 runtime, ZAP engine,
# release jar and bundled Chromium testing browser. The AppImage is read
# directly, never executed and never FUSE-mounted, with the two tools from the
# appimage-tools extra-data. Keep the whole AppDir tree at a stable path.
# The vendor's bytes run unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in opensuite.appimage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf stage opensuite squashfs-root appimage-tools

# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring the archive's recorded uid/gid would abort it.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] || {
    echo "appimage-tools stack incomplete" >&2; exit 1;
}

offset="$("$tools/appimage-offset" opensuite.appimage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

# -no-xattrs: the apply_extra sandbox cannot set security xattrs.
"$tools/unsquashfs" -q -no-xattrs -d stage -o "$offset" opensuite.appimage >/dev/null

[ -x stage/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x stage/usr/bin/OpenSuite ] || { echo "OpenSuite launcher missing after unpack" >&2; exit 1; }
ls stage/usr/lib/app/opensuite_*.jar >/dev/null 2>&1 || { echo "release jar missing after unpack" >&2; exit 1; }
[ -x stage/usr/lib/browser/chrome-linux/chrome ] || { echo "bundled Chromium missing after unpack" >&2; exit 1; }
[ -x stage/usr/lib/browser/chromedriver ] || { echo "chromedriver missing after unpack" >&2; exit 1; }

mv stage opensuite
rm -rf appimage-tools opensuite.appimage appimage-tools.tar.xz
