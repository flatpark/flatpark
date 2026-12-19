#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The payload is
# upstream's scribe-flatpark-x86_64.tar.xz: the /app tree out of the same
# flatpak build that produces their own scribe.flatpak, published on each
# release for this package. Contents sit at the archive root: bin/scribe (a
# Python launcher), share/scribe (the app's modules, sounds, stylesheet and the
# bundled Silero VAD model), share/glib-2.0/schemas, and lib/python3.X with
# numpy, requests and pywhispercpp (whisper.cpp built with Vulkan).
#
# Staged whole at a stable path, /app/extra/scribe. The manifest links the
# directories the launcher names by absolute /app path into it at build time.
# The desktop file, D-Bus service, icons and AppStream metainfo are shipped by
# the manifest: extra-data arrives on the user's machine after the export.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f scribe-app.tar.xz ] || { echo "missing extra-data: scribe-app.tar.xz" >&2; exit 1; }

rm -rf scribe
mkdir scribe
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's owners fails.
bsdtar --no-same-owner -xf scribe-app.tar.xz -C scribe

# Which file is the launcher? The tree's own desktop entry says so in its Exec
# line, and that is upstream's to rename (flatpark#130).
desktop=scribe/share/applications/io.github.tduarte.Scribe.desktop
[ -f "$desktop" ] || { echo "no desktop entry in the app tree to read the launcher from" >&2; exit 1; }
launcher="$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$desktop" | head -n1)"
[ -n "$launcher" ] || { echo "no Exec= in $desktop" >&2; exit 1; }
[ -x "scribe/bin/$launcher" ] || { echo "launcher '$launcher' from the desktop entry is not executable in the app tree" >&2; exit 1; }
# Beside the tree, not inside it: the upstream tree stays exactly as shipped.
printf '%s\n' "$launcher" > launcher

[ -f scribe/share/scribe/scribe/application.py ] || { echo "share/scribe/scribe missing from the app tree" >&2; exit 1; }
[ -f scribe/share/glib-2.0/schemas/gschemas.compiled ] || { echo "compiled GSettings schemas missing from the app tree" >&2; exit 1; }
set -- scribe/share/scribe/models/ggml-silero-*.bin
[ -f "$1" ] || { echo "the Silero VAD model is missing from the app tree" >&2; exit 1; }

# The compiled modules (numpy, pywhispercpp) load only on the Python they were
# built for. Upstream builds on the runtime this package runs on; if they move
# to a newer one first, the tree carries another python3.X and the update is
# held here instead of shipping an app that can't import its speech engine.
py="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
abi="$(python3 -c 'import sys; print("%d%d" % sys.version_info[:2])')"
set -- "scribe/lib/python$py/site-packages/_pywhispercpp.cpython-$abi-"*.so
[ -f "$1" ] || { echo "the app tree has no pywhispercpp for Python $py, the runtime's (found: $(ls -d scribe/lib/python3.* 2>/dev/null | tr '\n' ' '))" >&2; exit 1; }

rm -f scribe-app.tar.xz
