#!/usr/bin/env bash
# Update resolver for greycard.
#
# The same GitHub release also ships an AppImage, plus macOS and
# Windows archives. Take the official x86_64 Linux tar.gz. Among the
# releases that have it, pick the highest version number, not the
# newest publish date. There is no desktop aarch64 archive.
# Prints JSON on stdout:
#   { "version": "0.13.1", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "greycard.tar.gz", "url": "..." } ] }
set -euo pipefail

repo="jessolmstead/greycard"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | . as $r
        | .assets[]
        | select(.name | test("^greycard-[0-9][0-9.]*-x86_64-linux\\.tar\\.gz$"))
        | { published: $r.published_at,
            html: $r.html_url,
            ver: ($r.tag_name | ltrimstr("v")),
            url: .browser_download_url } ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve greycard release" >&2; exit 1; }
echo "resolved greycard $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[{filename:"greycard.tar.gz", url:$u}]}'
