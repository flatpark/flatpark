#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell
# supports it so a failure in either bsdtar process cannot leave a partial
# installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.gnome.Sdk. Upstream's .deb keeps the
# Tauri window binary, bundle.json, the daemon builds, the installer and the
# icon under usr/lib/river-pilot; keep the usr tree whole because the app
# resolves bundle.json and daemon/<platform> next to its executable (Debian
# packages.md, "What to keep"). The upstream usr/bin/river-pilot is a shell
# wrapper with /usr/lib/river-pilot hardcoded and is never run here.
LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f river-pilot.deb ] || { echo "missing extra-data: river-pilot.deb" >&2; exit 1; }

rm -rf stage river-pilot
mkdir stage
# --no-same-owner: a system-wide apply_extra runs as root with every capability
# dropped, so restoring the archive's recorded uid/gid fails.
bsdtar -xOf river-pilot.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

[ -x stage/usr/lib/river-pilot/river-pilot ] || {
  echo "river-pilot binary not found in .deb's usr/lib/river-pilot" >&2
  exit 1
}

mkdir river-pilot
mv stage/usr river-pilot/usr
rm -rf stage river-pilot.deb
