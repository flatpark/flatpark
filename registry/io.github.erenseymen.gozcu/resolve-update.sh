#!/usr/bin/env bash
# Update resolver for Gözcü: the latest GitHub release and its x86_64 tarball.
set -euo pipefail

repo="erenseymen/gozcu"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "gozcu-$version-linux-x86_64.tar.gz" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
[ -n "$version" ] && [ -n "$url" ] || { echo "no x86_64 tarball in the latest gozcu release" >&2; exit 1; }

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"gozcu.tar.gz", arch:"x86_64", url:$u}]}'
