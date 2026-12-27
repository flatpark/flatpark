#!/usr/bin/env bash
# Update resolver for CncCraft.
#
# The same GitHub release also ships a .deb and installers for Windows and
# macOS. Take the official Linux tar.gz. Release 2.2.0 and several before
# it publish that archive for x86_64 only. Among the releases that have it,
# pick the highest version number, not the newest publish date.
# Prints JSON on stdout:
#   { "version": "2.2.0", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "cnccraft.tar.gz", "url": "..." } ] }
set -euo pipefail

repo="freegroup/CncCraft"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            url: ([.assets[].browser_download_url | select(test("CncCraft-[0-9][0-9.]*-linux-x86_64\\.tar\\.gz$"))][0] // "") }
        | select(.url != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve CncCraft release" >&2
  exit 1
}
echo "resolved CncCraft $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[{filename:"cnccraft.tar.gz", url:$u}]}'
