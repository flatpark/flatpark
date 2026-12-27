#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. The .deb holds two
# binaries, usr/bin/bramble-desktop (the Tauri app) and usr/bin/bramble-proxy
# (the browser extension's native-messaging host). The app looks for the proxy
# beside itself, so the two stay together in /app/extra. The rest of the .deb
# is the apt signing key, icons and a desktop entry, which are not used here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f bramble.deb ] || { echo "missing extra-data: bramble.deb" >&2; exit 1; }

rm -rf stage
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: a system-wide install runs this as root with no capabilities.
bsdtar -xOf bramble.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
for bin in bramble-desktop bramble-proxy; do
  [ -f "stage/usr/bin/$bin" ] || { echo "$bin not found in .deb" >&2; exit 1; }
  mv -f "stage/usr/bin/$bin" "$bin"
  chmod 0755 "$bin"
done
# GTK takes the window class from argv[0]; this name makes it the app id.
ln -sf bramble-desktop app.bramble.desktop
rm -rf stage bramble.deb
