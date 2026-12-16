#!/bin/sh
set -eu

# The install-time runtime may not contain the host's locale; retain UTF-8 for archive names.
export LC_ALL=C.UTF-8

cd "${EXTRA_ROOT:-/app/extra}"
# libbsd0 and libmd0 support the Qt helper; the remaining Debian packages
# provide the libvips replacement tested for the image-send assertion (8.16.1).
debian_archives='libbsd0.deb libmd0.deb libvips42t64.deb
libcfitsio10t64.deb libcgif0.deb libimagequant0.deb libmatio13.deb
libopenexr-3-1-30.deb libspng0.deb libbz2-1.0.deb libcurl3t64-gnutls.deb
libhdf5-310.deb libimath-3-1-29t64.deb libgssapi-krb5-2.deb libldap2.deb
libnettle8t64.deb librtmp1.deb libssh2-1t64.deb libsz2.deb libaec0.deb
libhogweed6t64.deb libk5crypto3.deb libkrb5-3.deb libkrb5support0.deb
libsasl2-2.deb libkeyutils1.deb'
for archive in xiezuo.deb $debian_archives; do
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
for archive in $debian_archives; do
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
# Keep the replacement and its dependencies separate from the Qt helper.
mkdir vips
for library in libs/usr/lib/x86_64-linux-gnu/*.so.*; do
  case "${library##*/}" in libbsd.so.*|libmd.so.*) continue ;; esac
  cp -a "$library" vips/
done
[ -e vips/libvips-cpp.so.42 ] && [ -e vips/libvips.so.42 ] || {
  echo 'Expected libvips libraries not found' >&2; exit 1;
}
ln -s /usr/lib/x86_64-linux-gnu/libbz2.so.1 "$meeting/libbz2.so.1.0"
rm -rf stage libs xiezuo.deb $debian_archives
