#!/usr/bin/env bash
# Update resolver for LosOS.
#
# Prints the current version + the Linux x86_64 AppImage as JSON on stdout:
#   { "version": "0.8.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "losos.AppImage", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# Every LosOS release is published as a GitHub prerelease, so releases/latest
# never returns them; this walks the release list and includes prereleases.
# Not every release carries the Linux AppImage either (v0.9.0 does not), so
# releases without an asset matching exactly
# losos-app-linux-x86_64-<tag>.AppImage are skipped. The bare
# losos-app-linux-x86_64-<tag> binary and the .AppImage.sha256 beside the
# AppImage are why the match is exact rather than a suffix. The newest match is
# picked by published_at, not list position, because the API orders by tag
# creation.
set -euo pipefail

repo="dasmatus/losos"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100")"

# Drafts are not published yet; prereleases are included because all of
# upstream's releases (including the stable 0.8.0 line) are prereleases.
rel="$(jq '[ .[] | select(.draft == false)
             | .tag_name as $tag
             | select(any(.assets[]; .name == ("losos-app-linux-x86_64-" + $tag + ".AppImage"))) ]
           | sort_by(.published_at) | last // empty' <<<"$releases")"

version="$(jq -r '.tag_name // "" | ltrimstr("v")' <<<"${rel:-null}")"
tag="$(jq -r '.tag_name // ""' <<<"${rel:-null}")"
date="$(jq -r '.published_at // ""' <<<"${rel:-null}" | cut -c1-10)"
url="$(jq -r --arg n "losos-app-linux-x86_64-$tag.AppImage" \
  '.assets[]? | select(.name == $n) | .browser_download_url' <<<"${rel:-null}")"

if [ -z "$version" ] || [ -z "$url" ]; then
    echo "failed to resolve a release with losos-app-linux-x86_64-<tag>.AppImage" >&2
    exit 1
fi
echo "resolved losos $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"losos.AppImage", url:$u}]}'
