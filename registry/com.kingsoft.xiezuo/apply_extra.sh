#!/bin/sh
set -eu

# The install-time runtime may not contain the host's locale; retain UTF-8 for archive names.
export LC_ALL=C.UTF-8

cd "${EXTRA_ROOT:-/app/extra}"
for archive in xiezuo.deb libbsd0.deb libmd0.deb; do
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
rm -rf stage libs xiezuo.deb libbsd0.deb libmd0.deb
