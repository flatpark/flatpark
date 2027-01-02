#!/bin/sh
set -eu

# The install-time runtime may not contain the host's locale; retain UTF-8 for archive names.
export LC_ALL=C.UTF-8

# Runs offline at install time. The official release tarball holds one
# versioned top directory (rpgmakerlinux-<arch>-v<version>/) with install.sh,
# uninstall.sh and the nwjs/ tree: the launcher script, the bundled NW.js,
# cicpoffs, yad and the helper tools. Keep nwjs/ as shipped under a fixed path;
# the wrapper copies it into the app's data directory on first launch, because
# the launcher writes into its own tree.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f rpgmakerlinux.tar.gz ] || { echo "missing extra-data: rpgmakerlinux.tar.gz" >&2; exit 1; }

rm -rf stage rpgmakerlinux
mkdir stage
# --no-same-owner: a system-wide install runs this as root with every
# capability dropped, and restoring the archive's uid/gid would abort it.
bsdtar --no-same-owner -xf rpgmakerlinux.tar.gz -C stage

top="$(find stage -mindepth 1 -maxdepth 1 -type d -name 'rpgmakerlinux-*')"
[ "$(printf '%s\n' "$top" | wc -l)" -eq 1 ] || { echo "expected one rpgmakerlinux-* directory" >&2; exit 1; }
[ -x "$top/nwjs/packagefiles/nwjsstart-cicpoffs.sh" ] || { echo "launcher script not found in the tarball" >&2; exit 1; }
[ -d "$top/nwjs/nwjs" ] || { echo "bundled NW.js directory not found in the tarball" >&2; exit 1; }

mkdir rpgmakerlinux
mv "$top/nwjs" rpgmakerlinux/nwjs
# Record the upstream version so the wrapper refreshes its writable copy after
# an update.
basename "$top" | sed -e 's/^rpgmakerlinux-[^-]*-v//' > rpgmakerlinux/version

rm -rf stage rpgmakerlinux.tar.gz
