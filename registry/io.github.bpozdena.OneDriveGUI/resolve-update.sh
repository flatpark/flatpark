#!/usr/bin/env bash
# Update resolver for OneDriveGUI. Two payloads:
#   onedrivegui.AppImage  the latest GitHub release of bpozdena/OneDriveGUI;
#   onedrive.deb          the OneDrive client (abraunegg/onedrive) from the
#                         openSUSE Build Service repository that the client's
#                         own documentation points Debian/Ubuntu users to.
# The package version is the GUI's. The client is reported with its sha256 and
# size from the repository index, so update-pins.mjs re-pins it whenever a new
# build replaces the old one (OBS keeps only the current build), without a new
# <release>. Prints { "version", "releaseDate", "sources": [...] } on stdout;
# logs go to stderr. GH_API and OBS_BASE may be overridden for offline tests.
set -euo pipefail

repo="bpozdena/OneDriveGUI"
GH_API="${GH_API:-https://api.github.com}"
OBS_BASE="${OBS_BASE:-https://download.opensuse.org/repositories/home:/npreining:/debian-ubuntu-onedrive/Debian_13}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq; need awk

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "$GH_API/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
appimage="$(jq -r --arg n "OneDriveGUI-$version-x86_64.AppImage" \
  '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"
[ -n "$version" ] && [ -n "$appimage" ] || { echo "failed to resolve the OneDriveGUI release" >&2; exit 1; }

# The index lists every architecture; take the amd64 paragraph of `onedrive`.
# Fetched whole first: awk stops at the match, and piping curl into it would
# make curl fail on the closed pipe whenever more of the index follows.
index="$(curl -fsSL "$OBS_BASE/Packages")"
para="$(awk 'BEGIN { RS = "" }
  /(^|\n)Package: onedrive(\n|$)/ && /\nArchitecture: amd64(\n|$)/ { print; exit }' <<<"$index")"
field() { sed -n "s/^$1: //p" <<<"$para" | head -n1; }
deb_file="$(field Filename)"; deb_sha="$(field SHA256)"; deb_size="$(field Size)"
[ -n "$deb_file" ] && [ -n "$deb_sha" ] && [ -n "$deb_size" ] \
  || { echo "no amd64 onedrive package in $OBS_BASE/Packages" >&2; exit 1; }

echo "resolved OneDriveGUI $version ($date): $appimage" >&2
echo "resolved onedrive $(field Version): $OBS_BASE/$deb_file" >&2

jq -n --arg v "$version" --arg d "$date" --arg a "$appimage" \
      --arg u "$OBS_BASE/$deb_file" --arg s "$deb_sha" --argjson z "$deb_size" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"onedrivegui.AppImage", url:$a},
     {filename:"onedrive.deb", url:$u, sha256:$s, size:$z}]}'
