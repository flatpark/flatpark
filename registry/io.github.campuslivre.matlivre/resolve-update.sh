#!/usr/bin/env bash
# Update resolver for MatLivre: the highest stable GitHub release that ships
# matlivre.AppImage (x86_64). Prints JSON on stdout.
set -euo pipefail

repo="campuslivre/matlivre"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            ver: (.tag_name | ltrimstr("v")),
            url: ([.assets[].browser_download_url | select(test("/matlivre\\.AppImage$"))][0] // "") }
        | select(.url != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve MatLivre release" >&2
  exit 1
}
echo "resolved MatLivre $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"matlivre.AppImage", url:$u}]}'