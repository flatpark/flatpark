#!/bin/sh
set -eu

# The unpack below is a pipeline, and a plain `set -e` only sees the exit status
# of its LAST command; a first-stage failure part-way through would hand the
# second stage a truncated stream, which can still exit 0 and leave a partial
# tree. Flatpak verifies the extra-data digest before this script runs, so a
# corrupt download cannot get here, but a full disk mid-unpack can. /bin/sh is
# bash in org.freedesktop.Platform; the subshell probe keeps this a no-op rather
# than a hard failure on a shell without pipefail.
# shellcheck disable=SC3040
(set -o pipefail) 2> /dev/null && set -o pipefail || true

# Runs offline at install time inside org.freedesktop.Platform. Upstream ships
# Netcatty as a plain FHS .deb: the application directory lives under
# /usr/lib/netcatty (the native `netcatty` binary and its resources/ with et,
# mosh-client and ffmpeg; /opt/Netcatty and an Electron tree before 2.0.0),
# plus a desktop entry and icon. Keep the application directory at
# /app/extra/netcatty, the stable path the wrapper execs.
#
# Not staged: the /usr/bin symlinks, MIME cache and icon cache from the .deb's
# maintainer scripts, none of which apply inside Flatpak. The desktop file, icon and AppStream metainfo are
# shipped by the manifest at *build* time, because extra-data is fetched later
# on the user's machine and anything Flatpak must export cannot come from here.

LC_ALL=C
export LC_ALL

extra_root="${EXTRA_ROOT:-/app/extra}"
cd "$extra_root"

deb="netcatty.deb"
[ -f "$deb" ] || { echo "missing extra-data: $deb" >&2; exit 1; }

# The Platform runtime has no ar/dpkg, but bsdtar (libarchive) reads the .deb ar
# container directly; pipe its data member into a second bsdtar to unpack the
# tree (the inner data.tar compression is auto-detected).
rm -rf stage netcatty
mkdir stage
# --no-same-owner: on a system-wide install Flatpak runs apply_extra as root with
# every capability dropped, so restoring the archive's recorded uid/gid fails and
# aborts the unpack even though every member extracted fine.
bsdtar -xOf "$deb" 'data.tar*' | bsdtar --no-same-owner -xf - -C stage

# The launcher name and its directory are read out of the .deb's own desktop
# entry rather than hardcoded, so a rename upstream cannot ship a pin nobody can
# install. The first token of Exec may be a quoted path containing spaces,
# which a plain awk split would break; handle the quoted form first.
desktop="$(ls stage/usr/share/applications/*.desktop 2>/dev/null | grep -v url-handler | head -n 1 || true)"
[ -n "$desktop" ] || { echo "no desktop entry found in .deb" >&2; exit 1; }
exec_line="$(sed -n 's/^Exec=//p' "$desktop" | head -n 1)"
case "$exec_line" in
  '"'*)
    app_path="$(printf '%s\n' "$exec_line" | sed -n 's/^"\([^"]*\)".*/\1/p')"
    ;;
  *)
    app_path="$(printf '%s\n' "$exec_line" | awk '{print $1}')"
    ;;
esac
launcher="$(basename "$app_path")"
case "$app_path" in
  /*)
    app_dir="$(dirname "$app_path")"
    ;;
  *)
    # A bare command name (2.0.0: Exec=netcatty) resolves through a /usr/bin
    # symlink that the .deb's postinst creates, so it is not in the payload.
    # Find the application directory holding that executable instead; exactly
    # one candidate, or the layout changed in a way worth a look.
    app_dir=""
    for d in stage/opt/* stage/usr/lib/*; do
      [ -f "$d/$launcher" ] && [ -x "$d/$launcher" ] || continue
      [ -z "$app_dir" ] || { echo "several directories hold $launcher in .deb" >&2; exit 1; }
      app_dir="${d#stage}"
    done
    app_path="$app_dir/$launcher"
    ;;
esac

[ -n "$app_path" ] && [ -x "stage$app_dir/$launcher" ] || { echo "netcatty binary not found in .deb: $app_path" >&2; exit 1; }
# The app resolves its resources next to the executable, so the whole
# application directory moves as one.
mv "stage$app_dir" netcatty
rm -rf stage "$deb"
[ -x "netcatty/$launcher" ] || { echo "netcatty binary missing after stage" >&2; exit 1; }

# 1.x recorded chrome-sandbox setuid, and a system-wide install would write any
# setuid-root binary as-is into the deploy tree; nothing here needs one. Clear
# the bits explicitly rather than via a tar option, which would put every mode at the mercy of the umask
# apply_extra happens to run under.
chmod -R a-s netcatty

# Record the launcher name for the wrapper, which cannot read the .deb itself.
printf '%s\n' "$launcher" > netcatty-launcher
