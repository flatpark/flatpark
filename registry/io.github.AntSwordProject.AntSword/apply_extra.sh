#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform, on the user's
# machine, in /app/extra. Upstream ships AntSword's official Linux build as the
# AntSword-Loader zip: an electron-packager tree with a single versioned top
# directory (AntSword-Loader-vX.Y.Z-linux-<arch>/) holding the "AntSword"
# Electron launcher, the Electron 4 runtime (.pak/.bin/.dat, libffmpeg,
# libEGL/libGLESv2, swiftshader) and resources/loader.asar. Stage that tree
# whole at the fixed path /app/extra/antsword, which the wrapper execs. The
# desktop entry, icon and AppStream metainfo are shipped by the manifest at
# *build* time - extra-data is fetched later, so anything Flatpak must export
# cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f antsword.zip ] || { echo "missing extra-data: antsword.zip" >&2; exit 1; }

# bsdtar (libarchive) reads the zip. --no-same-owner: a system-wide install runs
# this as root with every capability dropped, so restoring the archive's
# recorded uid/gid would abort the unpack even though every member extracted.
rm -rf antsword stage
mkdir stage
bsdtar --no-same-owner -xf antsword.zip -C stage

# The top directory name carries the version and arch, which change on every
# release, so resolve it dynamically rather than hardcoding it - pin refreshes
# are automated and a hardcoded version would reach users as a failed install
# (com.tldraw.Offline hit exactly that, issue #130). There must be exactly one.
count="$(find stage -mindepth 1 -maxdepth 1 -type d | wc -l)"
[ "$count" = "1" ] || { echo "expected one top directory in the zip, found $count" >&2; exit 1; }
top="$(find stage -mindepth 1 -maxdepth 1 -type d)"

# electron-packager names the launcher after the productName ("AntSword").
# Verify it, and that the loader's own asar is present, so an upstream layout
# change fails the update check instead of shipping an app nobody can start.
launcher="AntSword"
[ -f "$top/$launcher" ] && [ -x "$top/$launcher" ] || { echo "Electron launcher '$launcher' not found in payload" >&2; exit 1; }
[ -f "$top/resources/loader.asar" ] || { echo "resources/loader.asar missing in payload" >&2; exit 1; }

mv "$top" antsword
rm -rf stage antsword.zip

# No chrome-sandbox ships in this build (it is unused under zypak anyway); clear
# any setuid bit defensively.
chmod -R a-s antsword 2>/dev/null || true

[ -x "antsword/$launcher" ] || { echo "AntSword launcher missing after stage" >&2; exit 1; }
# The loader keeps its one setting - the chosen working directory - in
# resources/.antSword.json, a path Electron's own boot code (electron.asar)
# builds from process.resourcesPath, i.e. inside this read-only /app tree, for
# both the read at start-up and the write at the end of the loader's set-up. A
# write there fails with EROFS and the loader never reaches the main program.
# Point that file at the app's writable config directory instead. /var/config is
# the sandbox's name for ~/.var/app/<id>/config, a fixed path, so a symlink made
# here works for every user. Until the loader writes it the link dangles, which
# the boot code treats as "no setting yet" and shows the loader.
ln -s /var/config/antsword.json "antsword/resources/.antSword.json"

# The wrapper reads the resolved launcher name from here rather than hardcoding
# it; it lives beside the app tree, not inside it, so the upstream tree stays as
# shipped.
printf '%s\n' "$launcher" > launcher
