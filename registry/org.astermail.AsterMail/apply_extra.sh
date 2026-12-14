#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream ships Aster
# Mail as a Tauri .deb: a single self-contained binary at
# usr/bin/aster-mail-desktop plus a custom GStreamer plugin under
# "usr/lib/Aster Mail/gstreamer-1.0" (libgsttauriasset.so, the tauri asset
# protocol used for media in mail). Tauri resolves that plugin relative to the
# executable (<exe dir>/../lib/<productName>), so the usr/ tree is kept whole at
# a stable path the wrapper execs: /app/extra/aster-mail/usr. The desktop file,
# icon and AppStream metainfo are shipped by the manifest at *build* time ---
# extra-data is fetched later on the user's machine, so anything Flatpak must
# export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f aster-mail.deb ] || { echo "missing extra-data: aster-mail.deb" >&2; exit 1; }

# The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb ar
# container directly; pipe its data member into a second bsdtar to unpack the FHS
# tree (the inner data.tar compression is auto-detected).
rm -rf stage aster-mail
mkdir stage
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
bsdtar -xOf aster-mail.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -x stage/usr/bin/aster-mail-desktop ] || { echo "aster-mail-desktop not found in .deb" >&2; exit 1; }

mkdir aster-mail
mv stage/usr aster-mail/usr
rm -rf stage aster-mail.deb
# Debian packages can record setuid bits; clear any so a system install writes none.
chmod -R a-s aster-mail
chmod +x aster-mail/usr/bin/aster-mail-desktop
[ -x aster-mail/usr/bin/aster-mail-desktop ] || { echo "aster-mail-desktop missing after stage" >&2; exit 1; }
