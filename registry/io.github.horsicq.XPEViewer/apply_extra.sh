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
# XPEViewer for Linux as a type-2 AppImage (an ELF stub with a SquashFS image
# appended) that bundles its own Qt 5, plugins and the xpeviewer data tree
# (Detect It Easy signatures, YARA rules, styles, translations). It is never
# executed or FUSE-mounted to read it; the appended SquashFS is unpacked
# directly with the appimage-tools extra-data.
#
# The whole AppDir tree is kept whole at /app/extra/xpeviewer: the binary
# finds its libraries through a $ORIGIN/../lib RUNPATH and its Qt plugins
# through the qt.conf beside it (usr/bin/qt.conf -> ../plugins), which only
# work while usr/bin, usr/lib and usr/plugins stay siblings.
#
# Translations: upstream's AppImage build script (create_appimage.sh) never
# copies the lang/*.qm files, so the AppImage ships an empty lang directory
# and the interface always falls back to English. The .deb of the same
# release carries the full set. Only those data files are taken from it -
# never the .deb's binary, which is linked against Qt 5.15 while the
# AppImage bundles an older Qt 5 - and they are put where this build looks
# for them: $data resolves to the executable's own directory (usr/bin) in a
# Flatpak layout, so lang/ belongs beside the binary, not under usr/lib.
# The remaining data dirs get the same treatment as symlinks into the
# AppImage's own usr/lib/xpeviewer tree, which stays untouched.
#
# The desktop file, icon and AppStream metainfo are shipped by the manifest at
# *build* time — extra-data is fetched later on the user's machine, so anything
# Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in xpeviewer.AppImage xpeviewer.deb appimage-tools.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring an archive's recorded uid/gid
# fails and aborts the unpack even though every member extracted fine.
rm -rf xpeviewer appimage-tools stage
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools=appimage-tools/bin
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

# Find where the appended SquashFS starts, then unpack from there.
# -no-xattrs: the sandbox can't set them, and the app doesn't need them.
offset="$("$tools/appimage-offset" xpeviewer.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
"$tools/unsquashfs" -q -no-xattrs -d xpeviewer -o "$offset" xpeviewer.AppImage >/dev/null

# AppRun is a symlink to the binary; resolve the name through that link rather
# than hardcoding it, so an upstream rename fails this check instead of
# shipping a pin nobody can install.
launcher="$(basename "$(readlink xpeviewer/AppRun)")"
[ -n "$launcher" ] && [ -x "xpeviewer/usr/bin/$launcher" ] \
    || { echo "no usr/bin/$launcher in the AppImage" >&2; exit 1; }
printf '%s\n' "$launcher" > launcher

# The Qt platform plugin the bundled Qt ships (xcb only today).
[ -f xpeviewer/usr/plugins/platforms/libqxcb.so ] \
    || { echo "no bundled Qt platform plugin in the AppImage" >&2; exit 1; }

# Translations from the same release's .deb (data files only, see above).
# The runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb ar
# container directly; pipe its data member into a second bsdtar.
mkdir stage
bsdtar -xOf xpeviewer.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage
deb_lang="stage/usr/lib/xpeviewer/lang"
[ -d "$deb_lang" ] || { echo "no lang directory in the .deb" >&2; exit 1; }
mkdir -p xpeviewer/usr/bin/lang
cp "$deb_lang"/*.qm xpeviewer/usr/bin/lang/
[ -n "$(ls xpeviewer/usr/bin/lang/*.qm 2>/dev/null)" ] \
    || { echo "no translations staged from the .deb" >&2; exit 1; }

# The other $data-relative lookups (signatures, styles, info, ...) resolve
# beside the binary too; link each one into the AppImage's own copy under
# usr/lib/xpeviewer instead of moving or duplicating it.
for d in db db_custom images info qss signatures yara_rules; do
    if [ -d "xpeviewer/usr/lib/xpeviewer/$d" ]; then
        ln -sfn "../lib/xpeviewer/$d" "xpeviewer/usr/bin/$d"
    fi
done

# Drop the downloads and staging now that the tree is staged — otherwise they
# sit on the user's disk for the life of the install.
rm -rf xpeviewer.AppImage xpeviewer.deb appimage-tools.tar.xz appimage-tools stage
