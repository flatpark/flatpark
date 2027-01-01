#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Unpack the
# official OSERT Suite AppImage, which carries the Java 25 runtime, ZAP engine,
# release jar and bundled Chromium testing browser. The AppImage is read
# directly, never executed and never FUSE-mounted, with the two tools from the
# appimage-tools extra-data. Keep the whole AppDir tree at a stable path.
# The vendor's bytes run unmodified.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in osertsuite.appimage appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf stage osertsuite squashfs-root appimage-tools

# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, so restoring the archive's recorded uid/gid would abort it.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] || {
    echo "appimage-tools stack incomplete" >&2; exit 1;
}

offset="$("$tools/appimage-offset" osertsuite.appimage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac

# -no-xattrs: the apply_extra sandbox cannot set security xattrs.
"$tools/unsquashfs" -q -no-xattrs -d stage -o "$offset" osertsuite.appimage >/dev/null

[ -x stage/AppRun ] || { echo "AppRun missing after unpack" >&2; exit 1; }
[ -x stage/usr/bin/OSERTSuite ] || { echo "OSERTSuite launcher missing after unpack" >&2; exit 1; }
ls stage/usr/lib/app/osertsuite_*.jar >/dev/null 2>&1 || { echo "release jar missing after unpack" >&2; exit 1; }
# Upstream's arm64 AppImage omits browser/ (it expects host Chromium, which
# Flatpak cannot see). Stage the Chrome for Testing linux-arm64 extra-data at
# the x86_64 AppImage's paths, so one layout serves both arches.
if [ ! -x stage/usr/lib/browser/chrome-linux/chrome ] && [ -f chrome.zip ]; then
    [ -f chromedriver.zip ] || { echo "missing extra-data: chromedriver.zip" >&2; exit 1; }
    rm -rf stage-browser stage/usr/lib/browser
    mkdir -p stage-browser stage/usr/lib/browser
    bsdtar --no-same-owner -xf chrome.zip -C stage-browser
    chrome_dir="$(find stage-browser -mindepth 1 -maxdepth 1 -type d -name 'chrome-*' | head -n1)"
    [ -n "$chrome_dir" ] && [ -f "$chrome_dir/chrome" ] || { echo "chrome missing in chrome.zip" >&2; exit 1; }
    mv "$chrome_dir" stage/usr/lib/browser/chrome-linux
    chmod 755 stage/usr/lib/browser/chrome-linux/chrome
    if [ -f stage/usr/lib/browser/chrome-linux/chrome_crashpad_handler ]; then
        chmod 755 stage/usr/lib/browser/chrome-linux/chrome_crashpad_handler
    fi

    bsdtar --no-same-owner -xf chromedriver.zip -C stage-browser
    driver_bin="$(find stage-browser -mindepth 2 -maxdepth 2 -type f -name chromedriver | head -n1)"
    [ -n "$driver_bin" ] && [ -f "$driver_bin" ] || { echo "chromedriver missing in chromedriver.zip" >&2; exit 1; }
    mv "$driver_bin" stage/usr/lib/browser/chromedriver
    chmod 755 stage/usr/lib/browser/chromedriver
    rm -rf stage-browser chrome.zip chromedriver.zip
fi

[ -x stage/usr/lib/browser/chrome-linux/chrome ] || { echo "bundled Chromium missing after unpack" >&2; exit 1; }
[ -x stage/usr/lib/browser/chromedriver ] || { echo "chromedriver missing after unpack" >&2; exit 1; }

mv stage osertsuite
rm -rf appimage-tools osertsuite.appimage appimage-tools.tar.xz
