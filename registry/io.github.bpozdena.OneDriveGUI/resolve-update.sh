#!/usr/bin/env bash
# Update resolver for OneDriveGUI. Two payloads:
#   onedrivegui.AppImage  the latest GitHub release of bpozdena/OneDriveGUI;
#   onedrive.deb          the OneDrive client (abraunegg/onedrive), the amd64
#                         build in the openSUSE Build Service repository
#                         home:npreining:debian-ubuntu-onedrive (Debian_13).
# The version names both: <GUI version>+onedrive<client version>, e.g.
# 2.4.0+onedrive2.5.12. A new client build therefore makes a new <release>, so
# a user can tell from `flatpak info` which client they run, and each change of
# either payload is recorded. The client keeps its sha256 and size from the
# repository index. The release date is the later of the GUI's release and the
# .deb's Last-Modified (the GUI's alone when the mirror does not say).
# Prints { "version", "releaseDate", "releaseUrl", "releaseNotes",
# "sources": [...] } on stdout; logs go to stderr. GH_API and OBS_BASE may be
# overridden for offline tests.
set -euo pipefail

repo="bpozdena/OneDriveGUI"
GH_API="${GH_API:-https://api.github.com}"
OBS_BASE="${OBS_BASE:-https://download.opensuse.org/repositories/home:/npreining:/debian-ubuntu-onedrive/Debian_13}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq; need awk

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "$GH_API/repos/$repo/releases/latest")"
gui_version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
gui_date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
gui_url="$(jq -r --arg r "$repo" '.html_url // ("https://github.com/" + $r + "/releases/tag/" + .tag_name)' <<<"$rel")"
appimage="$(jq -r --arg n "OneDriveGUI-$gui_version-x86_64.AppImage" \
  '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"
[ -n "$gui_version" ] && [ -n "$appimage" ] || { echo "failed to resolve the OneDriveGUI release" >&2; exit 1; }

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

# Debian version 1:2.5.12-1+np1+1.2 -> upstream 2.5.12 (no epoch, no revision).
deb_version="$(field Version)"
client_version="${deb_version#*:}"; client_version="${client_version%%-*}"
[ -n "$client_version" ] || { echo "no client version in the index" >&2; exit 1; }

# The .deb's Last-Modified dates a client-only update; unknown is not fatal.
deb_date=""
modified="$(curl -fsSIL "$OBS_BASE/$deb_file" 2>/dev/null \
  | tr -d '\r' | sed -n 's/^[Ll]ast-[Mm]odified: //p' | tail -n1)" || true
[ -n "$modified" ] && deb_date="$(date -u -d "$modified" +%F 2>/dev/null)" || true
date="$gui_date"
if [ -n "$deb_date" ] && [[ "$deb_date" > "$gui_date" ]]; then date="$deb_date"; fi

version="$gui_version+onedrive$client_version"
notes="<p>OneDriveGUI $gui_version with the OneDrive Client for Linux $client_version (openSUSE Build Service build $deb_version, amd64).</p>"

echo "resolved OneDriveGUI $gui_version ($gui_date): $appimage" >&2
echo "resolved onedrive $deb_version (${deb_date:-date unknown}): $OBS_BASE/$deb_file" >&2

jq -n --arg v "$version" --arg d "$date" --arg a "$appimage" \
      --arg ru "$gui_url" --arg rn "$notes" \
      --arg u "$OBS_BASE/$deb_file" --arg s "$deb_sha" --argjson z "$deb_size" \
  '{version:$v, releaseDate:$d, releaseUrl:$ru, releaseNotes:$rn, sources:[
     {filename:"onedrivegui.AppImage", url:$a},
     {filename:"onedrive.deb", url:$u, sha256:$s, size:$z}]}'
