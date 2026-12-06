#!/usr/bin/env bash
# Prints the latest stable Nexus Launcher x86_64 AppImage as resolver JSON.
set -euo pipefail
repo="domsvoboda/nexus-launcher"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "Nexus-Launcher-$version-x86_64.AppImage" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"
[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve nexus-launcher release" >&2; exit 1; }
echo "resolved nexus-launcher $version ($date): $url" >&2
jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"nexus.AppImage", url:$u}]}'
