#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Two downloads:
#   serein.deb                    upstream's Ubuntu package: one binary,
#                                 usr/bin/serein, plus icons and a desktop entry
#   gstreamer1.0-plugins-good.deb Debian's GStreamer Good plugins, of which only
#                                 libgstximagesrc.so is kept (see the manifest)
# The desktop entry, icon and metainfo are shipped by the manifest at *build*
# time: extra-data is fetched later on the user's machine, so anything Flatpak
# must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for archive in serein.deb gstreamer1.0-plugins-good.deb; do
  [ -f "$archive" ] || { echo "missing extra-data: $archive" >&2; exit 1; }
done

rm -rf stage gst-stage serein gst-plugins
mkdir stage gst-stage gst-plugins

# The Platform runtime has no `ar`/`dpkg`, but bsdtar (libarchive) reads the .deb
# ar container directly; pipe its data member into a second bsdtar.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
bsdtar -xOf serein.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
[ -f stage/usr/bin/serein ] || { echo "serein binary not found in .deb" >&2; exit 1; }
mv stage/usr/bin/serein serein
chmod +x serein

bsdtar -xOf gstreamer1.0-plugins-good.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C gst-stage
plugin="$(find gst-stage -name libgstximagesrc.so -type f | head -n 1)"
[ -n "$plugin" ] || { echo "libgstximagesrc.so not found in gst-plugins-good .deb" >&2; exit 1; }
mv "$plugin" gst-plugins/libgstximagesrc.so

rm -rf stage gst-stage serein.deb gstreamer1.0-plugins-good.deb
