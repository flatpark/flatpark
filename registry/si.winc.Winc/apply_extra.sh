#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The payload is
# Winc's official .deb for this architecture (amd64 or arm64; both are pinned
# under the same filename). Its usr/bin holds winc and the winc-pty terminal
# helper, and usr/lib/winc holds the winc-server binaries Winc copies to SSH
# hosts. Winc finds both next to itself (usr/bin, ../lib/winc), so the usr
# tree is kept whole.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f winc.deb ] || { echo "missing extra-data: winc.deb" >&2; exit 1; }

rm -rf stage winc
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf winc.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

for f in usr/bin/winc usr/bin/winc-pty; do
  [ -x "stage/$f" ] || { echo "$f not found in winc.deb" >&2; exit 1; }
done

mkdir winc
mv stage/usr winc/usr
# Desktop entries, icons, MIME data and file-manager actions are exported from
# the package's own files; the copies in the .deb are unused.
rm -rf winc/usr/share
rm -rf stage winc.deb
