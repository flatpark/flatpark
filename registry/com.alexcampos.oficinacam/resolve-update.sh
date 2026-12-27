#!/usr/bin/env bash
# Update resolver for Oficina CAM.
#
# The same GitHub release also ships an AppImage, Windows and macOS
# installers. Take the official Linux .deb. The Linux build is x86_64.
# Among the stable releases that have that archive, pick the highest
# version number, not the newest publish date and not releases/latest.
# Prereleases are skipped.
# Prints JSON on stdout:
#   { "version": "0.87.0", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "oficina-cam.deb", "url": "..." } ] }
set -euo pipefail

repo="gitalexcampos/oficina-cam"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            url: ([.assets[].browser_download_url | select(test("Oficina-CAM_[0-9][0-9.]*_linux-x64\\.deb$"))][0] // "") }
        | select(.url != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve Oficina CAM release" >&2
  exit 1
}
echo "resolved Oficina CAM $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[{filename:"oficina-cam.deb", url:$u}]}'
