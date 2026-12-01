#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The vendor
# archive provides the editors and launcher; krb5-gss provides the GSSAPI
# library needed by the bundled Qt. Exported desktop files, icon and metainfo
# are installed by the manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in euro-office.tar.xz krb5-gss.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
rm -rf opt usr krb5-gss
bsdtar --no-same-owner -xf euro-office.tar.xz
[ -x opt/euro-office/euro-office/DesktopEditors ] \
    || { echo "DesktopEditors missing in archive" >&2; exit 1; }
# The archive records the launcher as mode 644. The wrapper invokes it with
# /bin/sh, so the file does not need to be executable and is not chmod'd.
[ -f usr/bin/euro-office-euro-office ] \
    || { echo "vendor launcher missing in archive" >&2; exit 1; }
[ -f opt/euro-office/euro-office/libcef.so ] \
    || { echo "libcef.so missing in archive" >&2; exit 1; }

# Strip the archive's top-level directory so the wrapper can find lib/.
mkdir krb5-gss
bsdtar --no-same-owner --strip-components=1 -xf krb5-gss.tar.xz -C krb5-gss
[ -e krb5-gss/lib/libgssapi_krb5.so.2 ] \
    || { echo "GSSAPI library missing from krb5-gss.tar.xz" >&2; exit 1; }

rm -f euro-office.tar.xz krb5-gss.tar.xz
