#!/usr/bin/env bash
# Update resolver for Sonic Visualiser: the latest GitHub release's x86_64
# AppImage, as JSON on stdout. Tags are sv_v<version>; the asset name can
# spell the version differently (tag sv_v5.2, asset SonicVisualiser-5.2.0-…),
# so the asset is matched by its fixed prefix and suffix, not by the tag.
set -euo pipefail

repo="sonic-visualiser/sonic-visualiser"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("sv_v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^SonicVisualiser-[0-9][^/]*-x86_64\\.AppImage$")) | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Sonic Visualiser release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected one x86_64 AppImage, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved Sonic Visualiser $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"sonic-visualiser.AppImage", url:$u}]}'
