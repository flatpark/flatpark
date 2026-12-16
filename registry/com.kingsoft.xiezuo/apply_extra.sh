#!/bin/sh
set -eu

# The install-time runtime may not contain the host's locale; retain UTF-8 for archive names.
export LC_ALL=C.UTF-8

cd "${EXTRA_ROOT:-/app/extra}"
for archive in xiezuo.deb libbsd0.deb libmd0.deb libvips.tar.xz; do
  [ -f "$archive" ] || { echo "Missing extra-data: $archive" >&2; exit 1; }
done
mkdir stage libs
# The system helper runs as root without chown capabilities.
bsdtar -xOf xiezuo.deb 'data.tar*' | bsdtar -xf - --no-same-owner --no-same-permissions -C stage \
  --exclude './opt/xiezuo/chrome-sandbox' \
  --exclude './opt/xiezuo/libnss3.so' \
  --exclude './opt/xiezuo/libnssutil3.so' \
  --exclude './opt/xiezuo/libssl3.so' \
  --exclude './opt/xiezuo/libsmime3.so' \
  --exclude './opt/xiezuo/nss' \
  './opt/xiezuo'
for archive in libbsd0.deb libmd0.deb; do
  bsdtar -xOf "$archive" 'data.tar*' | bsdtar -xf - --no-same-owner --no-same-permissions -C libs
done
[ -x stage/opt/xiezuo/xiezuo ] && [ -f stage/opt/xiezuo/resources/app.asar ] || {
  echo 'Expected WPS Xiezuo executable or resources not found' >&2; exit 1;
}
mv stage/opt/xiezuo xiezuo
qt=xiezuo/resources/qt-tools
meeting=xiezuo/resources/app.asar.unpacked/node_modules/@quanshi/sdk-linux/build/MeetingSDK/Meeting
[ -d "$qt" ] && [ -d "$meeting" ] || { echo 'Expected helper directories not found' >&2; exit 1; }
cp -a libs/usr/lib/x86_64-linux-gnu/libbsd.so.0* libs/usr/lib/x86_64-linux-gnu/libmd.so.0* "$qt/"
ln -s /usr/lib/x86_64-linux-gnu/libbz2.so.1 "$meeting/libbz2.so.1.0"

# sharp 0.32 bundles a libvips with its own exported copy of GLib. Beside the
# runtime's GLib that GTK loads, it aborts on VIPS_IS_OBJECT when a picture is
# sent. The libvips prebuilt stack links the runtime's GLib instead; sharp's
# binding finds it through its DT_RPATH on the vendor directory, for both
# libvips-cpp.so.42 and the libvips.so.42 it needs, so no preload is involved.
mkdir libvips
bsdtar -xf libvips.tar.xz --no-same-owner --no-same-permissions --strip-components 1 -C libvips
[ -e libvips/lib/libvips-cpp.so.42 ] && [ -e libvips/lib/libvips.so.42 ] || {
  echo 'libvips.tar.xz has no lib/libvips-cpp.so.42 and lib/libvips.so.42' >&2; exit 1;
}
set -- xiezuo/resources/app.asar.unpacked/node_modules/sharp/vendor/*/linux-x64/lib
[ "$#" -eq 1 ] && [ -e "$1/libvips-cpp.so.42" ] || {
  echo "Expected one sharp vendor libvips, found: $*" >&2; exit 1;
}
rm -f "$1"/libvips*.so*
ln -s /app/extra/libvips/lib/libvips-cpp.so.42 /app/extra/libvips/lib/libvips.so.42 "$1/"
rm -rf stage libs xiezuo.deb libbsd0.deb libmd0.deb libvips.tar.xz
