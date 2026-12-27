#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream's .deb
# carries a self-contained .NET 10 / Avalonia build under usr/lib/pororoca and a
# usr/bin/pororoca script that execs it. Stage that directory whole at
# /app/extra/pororoca, unmodified: the .NET host checks every file listed in
# Pororoca.Desktop.deps.json at start. The desktop entry, icons and metainfo are
# shipped by the manifest at build time.
#
# The .deb is used rather than the portable zip: upstream builds it with
# PublishForInstallOnLinux, which keeps user data in ~/.config/Pororoca
# (XDG_CONFIG_HOME, redirected by Flatpak), while the portable build writes it
# beside the executable.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f pororoca.deb ] || { echo "missing extra-data: pororoca.deb" >&2; exit 1; }

rm -rf stage pororoca pororoca-launch
mkdir stage
# The runtime has no ar/dpkg; bsdtar reads the .deb's ar container directly.
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails.
bsdtar -xOf pororoca.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# Read the program path from the .deb's own launcher script
# (`exec /usr/lib/pororoca/Pororoca "$@"`) rather than hardcoding it.
[ -f stage/usr/bin/pororoca ] || { echo "usr/bin/pororoca missing from the .deb" >&2; exit 1; }
target="$(sed -n 's|^exec[[:space:]]\{1,\}\(/usr/lib/[^[:space:]"]*\).*|\1|p' stage/usr/bin/pororoca)"
[ "$(printf '%s\n' "$target" | grep -c .)" -eq 1 ] || { echo "could not read the program path from usr/bin/pororoca" >&2; exit 1; }
appdir="$(dirname "$target")"
exe="$(basename "$target")"
[ -x "stage$target" ] || { echo "program $target missing from the .deb" >&2; exit 1; }

mv "stage$appdir" pororoca
# A fixed name for the wrapper to exec across updates.
ln -s "pororoca/$exe" pororoca-launch
[ -x pororoca-launch ] || { echo "launcher link is broken" >&2; exit 1; }

rm -rf stage pororoca.deb
