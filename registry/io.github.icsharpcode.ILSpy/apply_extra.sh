#!/bin/sh
set -eu

# The unpack below pipes one archive into another, and a plain `set -e` only
# sees the exit status of the pipeline's LAST command; a first-stage failure
# part-way through would hand the second stage a truncated stream, which can
# still exit 0 and leave a partial tree. Flatpak verifies the extra-data
# digests before this script runs, so a corrupt download cannot get here, but
# a full disk mid-unpack can. /bin/sh is bash in org.freedesktop.Platform; the
# subshell probe keeps this a no-op rather than a hard failure on a shell
# without pipefail.
# shellcheck disable=SC3040
(set -o pipefail) 2>/dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# ILSpy for Linux as a self-contained .NET build in a zip: a flat directory
# with the ILSpy apphost executable, its managed assemblies, the bundled
# .NET runtime (libcoreclr and friends) and native libraries (SkiaSharp,
# HarfBuzz). Nothing is compiled; the tree is staged whole at
# /app/extra/ilspy, the stable path the wrapper execs.
#
# The zip is a flat archive (every file at the top level, no directory), so
# extracting it straight into ilspy/ gives the tree directly. bsdtar reads
# it; --no-same-owner because a system-wide install runs this as root with
# every capability dropped and restoring ownership would abort the unpack.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in ilspy.zip inter.zip; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

rm -rf ilspy fonts
mkdir ilspy fonts
bsdtar --no-same-owner -xf ilspy.zip -C ilspy
tmp="$(mktemp -d)"
bsdtar --no-same-owner -xf inter.zip -C "$tmp"

# The executable name is read from the tree rather than hardcoded, so an
# upstream rename fails this check instead of shipping a pin nobody can
# install. Every file listed in ILSpy.deps.json must be present - deleting
# or renaming one aborts the app at start.
[ -f ilspy/ILSpy.deps.json ] || { echo "no ILSpy.deps.json in the payload" >&2; exit 1; }
launcher="ILSpy"
[ -x "ilspy/$launcher" ] || { echo "no $launcher executable in the payload" >&2; exit 1; }
[ -x ilspy/createdump ] && chmod 755 ilspy/createdump || true
chmod 755 "ilspy/$launcher"
printf '%s\n' "$launcher" > launcher

# The UI's Inter typefaces: the six static instances the interface weights
# use, from the pinned Inter release (OFL-1.1). fonts.conf (from the
# manifest) adds this directory to the runtime's font stack, so the
# embedded-font family the theme asks for always resolves.
for face in Regular Medium SemiBold Bold Italic BoldItalic; do
    src="$tmp/extras/ttf/Inter-$face.ttf"
    [ -f "$src" ] || { echo "missing Inter face in inter.zip: $face" >&2; exit 1; }
    install -Dm644 "$src" "fonts/Inter-$face.ttf"
done
install -Dm644 "$tmp/LICENSE.txt" fonts/LICENSE.txt
rm -rf "$tmp"

# Drop the downloads now that the trees are staged — otherwise both sit on
# the user's disk for the life of the install.
rm -f ilspy.zip inter.zip
