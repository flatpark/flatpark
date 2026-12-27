#!/usr/bin/env bash
# Update resolver for Cherry 2: its newest 2.x GitHub release and x86_64
# AppImage.
#
# The same repository releases Cherry 3, a rewrite with another id
# (dev.muimi.cherry) and no AppImage. So this walks the list and takes the
# highest 2.x version, skipping 3.x and prereleases. If that release has no
# AppImage it fails, instead of settling on an older one.
set -euo pipefail

repo="muimidev/cherry"

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100")"

rel="$(jq '[.[] | select((.draft or .prerelease) | not)
            | select(.tag_name | test("^v2\\.[0-9]+\\.[0-9]+$"))
            | . + {parts: (.tag_name | ltrimstr("v") | split(".") | map(tonumber))}]
            | max_by(.parts)' <<<"$rels")"

version="$(jq -r '.tag_name // "" | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at // ""' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[]? | select(.name | test("^Cherry-[0-9][^/]*-x86_64\\.AppImage$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve cherry release" >&2; exit 1; }
echo "resolved cherry $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"cherry.AppImage", url:$u}]}'
