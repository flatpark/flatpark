#!/bin/sh
# Runs offline at install time inside org.kde.Platform. The payload is the app
# tree built by packaging/flatpak/io.github.robbsbro69.Rilfin.yml: our binary,
# mpvqt, libmpv and the libraries the KDE runtime does not ship. Qt and ffmpeg
# come from the runtime, so this is a few megabytes.
extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

[ -f Rilfin-flatpak-tree.tar.xz ] || {
    echo "missing extra-data: Rilfin-flatpak-tree.tar.xz" >&2
    exit 1
}

rm -rf rilfin
mkdir -p rilfin
# --no-same-owner: a system-wide install runs apply_extra as root with every
# capability dropped, so restoring the archive's recorded owner would abort.
bsdtar --no-same-owner -xf Rilfin-flatpak-tree.tar.xz -C rilfin

[ -x rilfin/bin/rilfin ] || {
    echo "Rilfin binary missing after unpack" >&2
    exit 1
}

rm -f Rilfin-flatpak-tree.tar.xz
