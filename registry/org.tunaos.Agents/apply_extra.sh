#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Agents' release
# tarball is the app's /app tree from upstream's own flatpak-builder build on
# the same runtime: agents/bin/agents and agents/share (desktop file, icons,
# metainfo and the compiled GSettings schema). It unpacks to the fixed path
# /app/extra/agents, which the wrapper runs. The desktop file, icons and
# metainfo are installed by the manifest at build time, since extra-data only
# arrives on the user's machine.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f agents.tar.xz ] || { echo "missing extra-data: agents.tar.xz" >&2; exit 1; }

rm -rf stage agents
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf agents.tar.xz -C stage

[ -d stage/agents ] || { echo "expected an agents/ directory in the tarball" >&2; exit 1; }
mv stage/agents agents

[ -x agents/bin/agents ] || { echo "agents/bin/agents missing after unpack" >&2; exit 1; }
[ -f agents/share/glib-2.0/schemas/gschemas.compiled ] \
    || { echo "compiled GSettings schema missing after unpack" >&2; exit 1; }

rm -rf stage agents.tar.xz
