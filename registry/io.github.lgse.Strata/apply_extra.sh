#!/bin/sh
set -eu

# Runs offline at install time inside org.gnome.Platform. Upstream ships Strata
# as a plain release tarball: one top-level directory holding the single
# `strata` binary next to its licenses, desktop entry, icon and D-Bus service
# files and its bundled plugins. Only the binary and the plugins are needed at
# run time - the desktop entry, icon and AppStream metainfo are shipped by the
# manifest at build time.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in strata.tar.gz appimage-tools.tar.xz ffmpegthumbnailer.tar.xz imagemagick.tar.xz; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done

rm -rf stage strata
mkdir stage
# --no-same-owner: on a system-wide install apply_extra runs as root with every
# capability dropped, so restoring the recorded runner uid/gid would fail.
bsdtar --no-same-owner -xf strata.tar.gz -C stage

bin="$(find stage -mindepth 2 -maxdepth 2 -type f -name strata -print | head -n1)"
[ -n "$bin" ] && [ -x "$bin" ] || { echo "no strata binary in release tarball" >&2; exit 1; }

mkdir -p strata/bin strata/share/strata
mv "$bin" strata/bin/strata

# First-party plugins (font, certificate, SQLite, hex previews, git status) are
# not compiled in: a release binary reads them from ../share/strata/plugins
# beside itself, and without the tree they are missing from Settings ->
# Plugins (lgse/strata docs/packaging.md, "Bundled plugins"). Older releases
# carry no plugins/ directory.
plugins="$(dirname "$bin")/plugins"
if [ -d "$plugins" ]; then
    mv "$plugins" strata/share/strata/plugins
    find strata/share/strata/plugins -type d -exec chmod 0755 {} +
    find strata/share/strata/plugins -type f -exec chmod 0644 {} +
fi

# Strata looks for <exe_dir>/../share/strata/install-source.toml - the marker
# its own AUR packages install - to learn that a package manager owns the
# binary. With it present the Updates settings show who installed Strata and
# how to update it, and in-place self-update is refused instead of trying to
# overwrite a read-only /app/extra.
# `provider` tells Strata which kind of package this is; without it the marker
# means an AUR package and its update check fails (lgse/strata#1503). 1.5.1
# ignores the key, later releases read it.
cat > strata/share/strata/install-source.toml <<'MARKER'
provider = "flatpak"
manager = "Flatpak"
update_command = "flatpak update io.github.lgse.Strata"
MARKER

rm -rf stage strata.tar.gz

# Each prebuilt archive has one top-level <stack>/ directory holding bin/; the
# links in /app/bin point into them.
for stack in appimage-tools ffmpegthumbnailer imagemagick; do
    rm -rf "$stack"
    bsdtar --no-same-owner -xf "$stack.tar.xz"
    rm -f "$stack.tar.xz"
done
for tool in appimage-tools/bin/unsquashfs ffmpegthumbnailer/bin/ffmpegthumbnailer \
            imagemagick/bin/magick imagemagick/bin/raw-identify \
            imagemagick/bin/simple_dcraw imagemagick/bin/dcraw_emu; do
    [ -x "$tool" ] || { echo "missing $tool after unpacking" >&2; exit 1; }
done
