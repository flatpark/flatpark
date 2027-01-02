#!/usr/bin/env bash
# Update resolver for InventCraft.
#
# The same GitHub release also ships Windows installers, macOS archives,
# AppImages and latest.json. Take the official Linux tar.gz for x86_64 and
# aarch64. Among the stable releases that have both archives, pick the
# highest version number, not the newest publish date and not
# releases/latest. Prereleases are skipped.
# Prints JSON on stdout:
#   { "version": "0.7.0", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "inventcraft.tar.gz", "arch": "x86_64", "url": "..." },
#                  { "filename": "inventcraft.tar.gz", "arch": "aarch64", "url": "..." } ] }
set -euo pipefail

repo="Artis-98/inventcraft"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            x86: ([.assets[].browser_download_url | select(test("InventCraft-[0-9][0-9.]*-linux-x86_64\\.tar\\.gz$"))][0] // ""),
            arm: ([.assets[].browser_download_url | select(test("InventCraft-[0-9][0-9.]*-linux-aarch64\\.tar\\.gz$"))][0] // "") }
        | select(.x86 != "" and .arm != "") ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url_x86="$(jq -r '.x86 // empty' <<<"$best")"
url_arm="$(jq -r '.arm // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve InventCraft release" >&2
  exit 1
}
echo "resolved InventCraft $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg ux "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[
     {filename:"inventcraft.tar.gz", arch:"x86_64", url:$ux},
     {filename:"inventcraft.tar.gz", arch:"aarch64", url:$ua}
   ]}'
