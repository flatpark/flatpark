#!/usr/bin/env bash
# Update resolver for Premation.
#
# The same GitHub release also ships installers for Windows and macOS, and a
# separate SDK zip. Take the official AppImage. There is no tar.gz or .deb of
# the same release. The Linux build is x86_64. Among the stable releases that
# have that AppImage, pick the highest version number, not the newest publish
# date and not releases/latest. Prereleases are skipped.
# Prints JSON on stdout:
#   { "version": "1.2.6", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "premation.AppImage", "url": "..." } ] }
set -euo pipefail

repo="isroil01/premation"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=40" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            url: ([.assets[].browser_download_url | select(test("Premation-Linux-x86_64\\.AppImage$"))][0] // "") }
        | select(.url != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve Premation release" >&2
  exit 1
}
echo "resolved Premation $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[{filename:"premation.AppImage", url:$u}]}'
