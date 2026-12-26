#!/usr/bin/env bash
# The latest LovelyMiscLab release and its Linux x86_64 executable, as JSON on
# stdout. Releases are tagged v<version> and carry one asset per platform; the
# Linux build is the bare executable whose name ends in -linux-x64.
set -euo pipefail

repo="LovelyTeams/LovelyMiscLab"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("-linux-x64$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve the LovelyMiscLab release" >&2; exit 1; }
echo "resolved LovelyMiscLab $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"LovelyMiscLab-linux-x64", url:$u}]}'
