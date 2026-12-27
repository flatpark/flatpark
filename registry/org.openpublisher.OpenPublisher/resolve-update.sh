#!/usr/bin/env bash
# Update resolver for Open Publisher: highest stable GitHub release that ships
# openpublisher5_amd64-linux.deb. Prints JSON on stdout.
set -euo pipefail

repo="rmellis/open-publisher"
asset_re='^openpublisher5_amd64-linux\.deb$'

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=100" | jq --arg re "$asset_re" '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^[0-9]+(\\.[0-9]+)+$"))
        | { published: .published_at,
            ver: .tag_name,
            url: ([.assets[]?.browser_download_url | select(. | split("/")[-1] | test($re))][0] // "") }
        | select(.url != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve Open Publisher .deb release" >&2
  exit 1
}
echo "resolved Open Publisher $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"openpublisher.deb", url:$u}]}'