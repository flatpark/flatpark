#!/bin/sh
set -eu

# The unpack below is a pipeline. Enable pipefail when the runtime shell supports
# it so a failure in either bsdtar process cannot leave a partial installation.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Platform. Upstream's .deb
# is a plain FHS tree with two self-contained binaries: usr/bin/quiet_md (the
# app; its assets are embedded) and usr/bin/quiet (the command line tool). Keep
# both at the stable path the wrappers exec: /app/extra/quiet/.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f app.deb ] || { echo "missing extra-data: app.deb" >&2; exit 1; }

rm -rf stage quiet
mkdir stage
# --no-same-owner is required because a system-wide apply_extra runs as root with
# every capability dropped and cannot restore archive ownership.
bsdtar -xOf app.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
for bin in quiet_md quiet; do
  [ -x "stage/usr/bin/$bin" ] || { echo "$bin not found in .deb" >&2; exit 1; }
done
mkdir quiet
mv stage/usr/bin/quiet_md stage/usr/bin/quiet quiet/
rm -rf stage app.deb
