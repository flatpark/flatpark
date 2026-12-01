#!/usr/bin/env bash
# Update resolver for ArtCraft Launcher.
#
# The same GitHub release also ships an AppImage, a .deb, an .rpm and a
# .flatpak bundle. Take the official Linux tar.gz for x86_64 and
# aarch64. Among the releases that have both, pick the highest version
# number, not the newest publish date.
# Prints JSON on stdout:
#   { "version": "0.20.7", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "artcraft-launcher.tar.gz", "arch": "x86_64", "url": "..." },
#                  { "filename": "artcraft-launcher.tar.gz", "arch": "aarch64", "url": "..." } ] }
set -euo pipefail

repo="storytold/craft-launcher"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | . as $r
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            x86: ([.assets[].browser_download_url | select(test("artcraft-launcher-[0-9][0-9.]*-linux-x86_64\\.tar\\.gz$"))][0] // ""),
            arm: ([.assets[].browser_download_url | select(test("artcraft-launcher-[0-9][0-9.]*-linux-aarch64\\.tar\\.gz$"))][0] // "") }
        | select(.x86 != "" and .arm != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url_x86="$(jq -r '.x86 // empty' <<<"$best")"
url_arm="$(jq -r '.arm // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve ArtCraft Launcher release" >&2
  exit 1
}
echo "resolved ArtCraft Launcher $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg ux "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[
     {filename:"artcraft-launcher.tar.gz", arch:"x86_64", url:$ux},
     {filename:"artcraft-launcher.tar.gz", arch:"aarch64", url:$ua}
   ]}'
