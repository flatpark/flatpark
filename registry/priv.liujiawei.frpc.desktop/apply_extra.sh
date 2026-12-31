#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The upstream Debian
# package is a plain FHS tree whose payload is a single self-contained Tauri
# binary (usr/bin/frpc-desktop; the frontend assets are embedded in the binary).
# We keep only that binary at a stable path the wrapper expects:
# /app/extra/frpc-desktop. The desktop file, icon and AppStream metainfo are
# shipped by the manifest at *build* time — extra-data is fetched later on the
# user's machine, so anything Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f frpc-desktop.deb ] || { echo "missing extra-data: frpc-desktop.deb" >&2; exit 1; }

# The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb
# ar container directly; pipe its data member into a second bsdtar to unpack the
# tree (the inner data.tar compression is auto-detected).
rm -rf stage frpc-desktop
mkdir stage
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
bsdtar -xOf frpc-desktop.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The .deb's own desktop entry names the launcher binary, so a renamed binary
# in a later release is still found (and fails loudly if it is missing).
desktop=$(find stage/usr/share/applications -name '*.desktop' | head -n 1)
[ -n "$desktop" ] || { echo "no .desktop in .deb" >&2; exit 1; }
binary=$(sed -n 's/^Exec=//p' "$desktop" | head -n 1 | sed 's/ %[A-Za-z]*$//; s:.*/::')
[ -n "$binary" ] && [ -x "stage/usr/bin/$binary" ] || {
  echo "launcher '$binary' from $desktop not found in usr/bin" >&2
  exit 1
}
mv "stage/usr/bin/$binary" frpc-desktop
rm -rf stage frpc-desktop.deb
chmod +x frpc-desktop
