#!/bin/sh
set -eu

# Runs offline at install time inside org.freedesktop.Platform. The download is
# upstream's x86_64 AppImage: an ELF stub with a SquashFS filesystem appended.
# It is never executed or mounted; appimage-offset (from the appimage-tools
# extra-data) finds where the SquashFS starts and unsquashfs unpacks it.
#
# The result is upstream's linuxdeploy AppDir, kept whole at a stable path,
# /app/extra/losos, because every part of it finds the next by relative path:
#   AppRun                 upstream's entry point, not run here: losos-wrapper
#                          sources the GTK hook and execs AppRun.wrapped itself
#                          (why: the comment in losos-wrapper)
#   apprun-hooks/          linuxdeploy-plugin-gtk.sh points GTK, GIO, GSettings
#                          and GdkPixbuf at usr/; losos-fallbacks.sh is unused
#   AppRun.wrapped         puts usr/lib on LD_LIBRARY_PATH, usr/bin on PATH,
#                          changes into usr/ and runs the desktop entry's Exec=
#   usr/bin/               the launcher binary from the AppDir desktop entry
#   usr/lib/               the bundled glib, GTK 3, libsoup 3 and WebKitGTK, plus
#                          usr/lib/losos-lend and usr/lib/losos-mesa
#   usr/lib/x86_64-linux-gnu/webkit2gtk-4.1/
#                          WebKitWebProcess and WebKitNetworkProcess, which the
#                          bundled libwebkit2gtk finds relative to usr/
#   usr/share/losos-fonts  the bundled fallback font and fontconfig file
#
# libsecret-tools.deb provides /app/extra/helpers/usr/bin/secret-tool, which
# losos-app invokes during box discovery and connection.
#
# The desktop file, app icon and AppStream metainfo are shipped by the manifest
# at *build* time — extra-data is fetched later on the user's machine, so
# anything Flatpak must export cannot come from here.

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

for f in losos.AppImage appimage-tools.tar.xz libsecret-tools.deb; do
    [ -f "$f" ] || { echo "missing extra-data: $f" >&2; exit 1; }
done
rm -rf losos squashfs-root appimage-tools helpers

# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root
# with every capability dropped, so restoring the archive's recorded uid/gid
# would fail and abort the unpack.
bsdtar --no-same-owner -xf appimage-tools.tar.xz
tools="$extra_root/appimage-tools/bin"
[ -x "$tools/appimage-offset" ] && [ -x "$tools/unsquashfs" ] \
    || { echo "appimage-tools stack incomplete" >&2; exit 1; }

offset="$("$tools/appimage-offset" losos.AppImage)"
case "$offset" in
    ''|*[!0-9]*) echo "appimage-offset did not return a number: '$offset'" >&2; exit 1 ;;
esac
# -no-xattrs: the sandbox can't set them, and the app doesn't need them.
"$tools/unsquashfs" -q -no-xattrs -d squashfs-root -o "$offset" losos.AppImage >/dev/null

app=squashfs-root
[ -x "$app/AppRun" ]                 || { echo "AppRun missing from the AppDir" >&2; exit 1; }
[ -x "$app/AppRun.wrapped" ]         || { echo "AppRun.wrapped missing from the AppDir" >&2; exit 1; }
[ -f "$app/apprun-hooks/linuxdeploy-plugin-gtk.sh" ] \
    || { echo "linuxdeploy GTK hook missing from the AppDir" >&2; exit 1; }
[ -f "$app/apprun-hooks/losos-fallbacks.sh" ] \
    || { echo "LosOS fallbacks hook missing from the AppDir" >&2; exit 1; }

# losos-wrapper does AppRun's job without AppRun, so a hook that a later release
# adds there would be skipped silently. Pin refreshes are merged without a
# human: fail unless AppRun sources exactly the two hooks the wrapper knows.
hooks="$(sed -nE 's/^[[:space:]]*(source|\.)[[:space:]]+//p' "$app/AppRun" \
    | tr -d "\"'" | sed 's|.*/||' | sort | tr '\n' ' ')"
[ "$hooks" = "linuxdeploy-plugin-gtk.sh losos-fallbacks.sh " ] \
    || { echo "AppRun sources other hooks than losos-wrapper expects: $hooks" >&2; exit 1; }

# AppRun.wrapped starts the binary named by Exec= in the AppDir's own desktop
# entry, so that entry is what a rename upstream would change. Pin refreshes
# are merged without a human: check it names exactly one launcher that exists,
# rather than hardcoding usr/bin/losos-app here.
set -- "$app"/*.desktop
[ "$#" -eq 1 ] && [ -e "$1" ] || { echo "expected one .desktop in the AppDir root" >&2; exit 1; }
exec_line="$(sed -n 's/^Exec=//p' "$1" | head -n1)"
launcher="$(basename "${exec_line%% *}")"
[ -n "$launcher" ] && [ -x "$app/usr/bin/$launcher" ] \
    || { echo "launcher '$launcher' from the AppDir's desktop entry not in usr/bin" >&2; exit 1; }

[ -f "$app/usr/lib/libwebkit2gtk-4.1.so.0" ] \
    || { echo "bundled libwebkit2gtk-4.1 missing from the AppDir" >&2; exit 1; }
[ -x "$app/usr/lib/x86_64-linux-gnu/webkit2gtk-4.1/WebKitWebProcess" ] \
    && [ -x "$app/usr/lib/x86_64-linux-gnu/webkit2gtk-4.1/WebKitNetworkProcess" ] \
    || { echo "bundled WebKit helper processes missing from the AppDir" >&2; exit 1; }

mkdir helpers
bsdtar -xOf libsecret-tools.deb 'data.tar*' | bsdtar --no-same-owner -xf - -C helpers
[ -x helpers/usr/bin/secret-tool ] || { echo "secret-tool missing from libsecret-tools.deb" >&2; exit 1; }

mv "$app" losos

# Drop the 120 MiB AppImage, the Debian archive and the extractor now that the
# tree is staged; whatever is left in /app/extra stays on the user's disk.
rm -rf losos.AppImage appimage-tools.tar.xz appimage-tools libsecret-tools.deb
