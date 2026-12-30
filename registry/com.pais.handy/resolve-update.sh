#!/usr/bin/env bash
# Resolve Handy's official Linux x86_64 and aarch64 Debian release assets.
set -euo pipefail

repo="cjpais/Handy"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg name "Handy_${version}_$1.deb" \
    '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel"
}
url_x86="$(asset amd64)"
url_arm="$(asset arm64)"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve Handy Linux .deb release" >&2
  exit 1
}
echo "resolved Handy $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"handy.deb", arch:"x86_64", url:$u},
    {filename:"handy.deb", arch:"aarch64", url:$ua}
  ]}'
