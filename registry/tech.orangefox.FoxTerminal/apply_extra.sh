#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The upstream tarball
# is a complete FoxTerminal install — the app, the project's forked VTE, the
# gresource bundle, GSettings schemas, icons, plugins and translations — built
# with prefix /app/foxterminal, which the manifest symlinks to this directory.
# So the tree goes in as-is; nothing is moved or rewritten (those paths are
# compiled into the binary and could not be moved anyway).
#
# The desktop file, icon and AppStream metainfo are installed by the manifest
# at *build* time: extra-data is fetched later on the user's machine, so
# anything Flatpak has to export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f foxterminal.tar.gz ] || { echo "missing extra-data: foxterminal.tar.gz" >&2; exit 1; }

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
tar --no-same-owner --no-same-permissions -xzf foxterminal.tar.gz

# These paths are part of the upstream install layout used by the wrapper
# and the packaged app. Reject a repin if any required component is missing.
for executable in bin/foxterminal libexec/foxterminal-agent; do
    [ -x "$executable" ] || { echo "Missing executable in FoxTerminal archive: $executable" >&2; exit 1; }
done
for resource in lib/libvte-2.91-gtk4.so.0 \
    share/foxterminal/foxterminal.gresource \
    share/glib-2.0/schemas/gschemas.compiled; do
    [ -f "$resource" ] || { echo "Missing runtime file in FoxTerminal archive: $resource" >&2; exit 1; }
done

rm -f foxterminal.tar.gz
