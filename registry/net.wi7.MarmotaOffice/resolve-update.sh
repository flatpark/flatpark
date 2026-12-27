#!/usr/bin/env bash
# Prints the latest release as JSON for FlatPark; logs go to stderr.
set -euo pipefail
repo="wi-wissen/marmota-office"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '[.assets[] | select(.name | test("-linux-x64\\.tar\\.gz$"))][0].browser_download_url // empty' <<<"$rel")"
[ -n "$version" ] && [ -n "$url" ] || { echo "no Linux build in the latest release" >&2; exit 1; }
echo "resolved Marmota Office $version ($date): $url" >&2
jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"marmota-office.tar.gz", arch:"x86_64", url:$u}]}'
