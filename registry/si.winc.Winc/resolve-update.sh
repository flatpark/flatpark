#!/usr/bin/env bash
# Update resolver for Winc.
#
# Prints the latest release and its Linux .debs (x86_64 and aarch64) as JSON
# on stdout; logs go to stderr. Tags carry a "v" prefix (v0.2.0) and the asset
# names don't (Winc-0.2.0-linux-x64.deb). The names are built from the tag and
# matched exactly: each release also ships AppImages, .rpms, an Arch package
# and the macOS and Windows builds.
set -euo pipefail

repo="DEEIX-AI/Winc"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset_url() {
  jq -r --arg a "Winc-${version}-linux-$1.deb" \
    '.assets[] | select(.name == $a) | .browser_download_url' <<<"$rel"
}
url_x86_64="$(asset_url x64)"
url_aarch64="$(asset_url arm64)"

[ -n "$version" ] && [ -n "$url_x86_64" ] && [ -n "$url_aarch64" ] || {
  echo "failed to resolve Winc release" >&2; exit 1; }
echo "resolved Winc $version ($date): $url_x86_64 $url_aarch64" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  --arg r "https://github.com/$repo/releases/tag/$tag" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[
     {filename:"winc.deb", arch:"x86_64",  url:$ux},
     {filename:"winc.deb", arch:"aarch64", url:$ua}]}'
