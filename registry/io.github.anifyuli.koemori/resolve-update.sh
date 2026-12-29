#!/usr/bin/env bash
# Prints Koemori's latest release and its x86_64 AppImage as JSON.
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/Anifyuli/koemori/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
url="$(jq -r --arg n "Koemori_Purevoice-$version-x86_64.AppImage" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve the Koemori release" >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"koemori.AppImage", url:$u}]}'
