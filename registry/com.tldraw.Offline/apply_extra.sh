#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# tldraw office (formerly tldraw offline) as an electron-builder .deb: a plain
# FHS tree with the whole app under /opt (the Chromium launcher, its .pak
# resources, libffmpeg/ANGLE/SwiftShader and the bundled SDK type stubs) plus
# icons, a .desktop and a shared-mime-info file. Unpack the .deb's data member and keep
# just the app directory at a stable, space-free path the wrapper execs:
# /app/extra/tldraw-offline. The directory is renamed but its contents are
# untouched — the launcher keeps its upstream name. The desktop file, icons,
# MIME definition and AppStream metainfo are shipped by the manifest at *build*
# time — extra-data is fetched later on the user's machine, so anything Flatpak
# must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

rm -rf stage tldraw-offline appimage-tools

if [ -f tldraw-offline.deb ]; then
    # The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb ar
    # container directly; pipe its data member into a second bsdtar to unpack the
    # tree (the inner data.tar compression is auto-detected).
    mkdir stage
    # --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
    # every capability dropped, so restoring the archive's recorded uid/gid fails and
    # aborts the unpack even though every member extracted fine.
    bsdtar -xOf tldraw-offline.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

    # Which file is the launcher, and which directory holds the app? Read both out of
    # the .desktop file upstream ships in the same .deb, whose Exec is an absolute
    # path into the app directory:
    #
    #   Exec="/opt/tldraw office/tldraw-offline" %U
    #
    # Neither is hardcoded because upstream has renamed both: v1.11.0 shipped the
    # launcher as `@tldesktop`, v1.12.0 renamed it to `tldraw-offline`, and because
    # pin refreshes are automated that rename reached users as `apply_extra script
    # failed, exit status 256` (issue #130). v1.24.0 then renamed the product to
    # "tldraw office", moving the tree from "/opt/tldraw offline" to
    # "/opt/tldraw office" (the launcher and .desktop names were kept). There is
    # exactly one .desktop in the .deb; take it whatever it is called.
    set -- stage/usr/share/applications/*.desktop
    [ "$#" -eq 1 ] && [ -f "$1" ] \
        || { echo "expected exactly one .desktop file in .deb to resolve the launcher from" >&2; exit 1; }
    exec_path="$(sed -n 's/^Exec=//p' "$1" | head -n1 \
        | sed -e 's/[[:space:]]*%[a-zA-Z].*$//' -e 's/^"//' -e 's/"$//')"
    case "$exec_path" in
        /opt/?*/?*) ;;
        *) echo "unexpected Exec= path in the .deb's .desktop file: $exec_path" >&2; exit 1 ;;
    esac
    launcher="${exec_path##*/}"
    app_dir="stage${exec_path%/*}"
    [ -d "$app_dir" ] || { echo "app directory not found in .deb: ${exec_path%/*}" >&2; exit 1; }
    [ -x "$app_dir/$launcher" ] \
        || { echo "launcher from Exec= not executable in .deb: $exec_path" >&2; exit 1; }

    mv "$app_dir" tldraw-offline
    rm -rf stage tldraw-offline.deb
elif [ -f tldraw-offline.AppImage ]; then
    # Upstream ships ARM64 only as an electron-builder AppImage.
    [ -f appimage-tools.tar.xz ] || { echo "missing extra-data: appimage-tools.tar.xz" >&2; exit 1; }
    bsdtar --no-same-owner -xf appimage-tools.tar.xz
    tools="$extra_root/appimage-tools/bin"
    [ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
        || { echo "appimage-tools stack incomplete" >&2; exit 1; }
    offset="$("$tools/appimage-offset" tldraw-offline.AppImage)"
    case "$offset" in
        ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
    esac
    "$tools/unsquashfs" -q -no-xattrs -o "$offset" -d tldraw-offline tldraw-offline.AppImage >/dev/null
    [ -f tldraw-offline/AppRun ] || { echo "AppRun missing from AppImage" >&2; exit 1; }
    name="$(sed -n 's|^BIN="\$APPDIR/\([^"]*\)".*|\1|p' tldraw-offline/AppRun | head -n1)"
    [ -n "$name" ] || { echo "could not read launcher name from AppRun" >&2; exit 1; }
    if [ -x "tldraw-offline/$name.bin" ]; then
        launcher="$name.bin"
    elif [ -x "tldraw-offline/$name" ]; then
        launcher="$name"
    else
        echo "launcher '$name' from AppRun not executable in tldraw-offline/" >&2
        exit 1
    fi
    rm -rf tldraw-offline.AppImage appimage-tools.tar.xz appimage-tools
else
    echo "missing extra-data: tldraw-offline.deb or tldraw-offline.AppImage" >&2
    exit 1
fi

# The wrapper reads the resolved name from here rather than hardcoding it. It
# lives beside the app tree, not inside it, so the upstream tree stays as
# shipped.
printf '%s\n' "$launcher" > launcher
[ -x "tldraw-offline/$launcher" ] || { echo "tldraw offline launcher missing after stage" >&2; exit 1; }
