#!/usr/bin/env bash
# Update resolver for Cecilia.
#
# Prints the latest version, release date and the official Linux x86_64
# AppImage as JSON on stdout; logs go to stderr. Hashing and manifest rewriting
# are handled by FlatPark's update automation.
set -euo pipefail

repo="Wesley-Young/Cecilia"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

# releases/latest excludes prereleases and drafts.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The only Linux build is the x86_64 Velopack AppImage,
# `Cecilia-<version>-linux-x64.AppImage`. Match exactly one such asset.
url="$(jq -r --arg v "$version" '[.assets[] | select(.name == "Cecilia-\($v)-linux-x64.AppImage") | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve Cecilia release" >&2
  exit 1
}
echo "resolved Cecilia $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"app.AppImage", arch:"x86_64", url:$u}]}'
