#!/usr/bin/env bash
# Update resolver for Quiet.
#
# Prints the latest version, release date and the official Linux x86_64 .deb as
# JSON on stdout; logs go to stderr. Hashing and manifest rewriting are handled
# by FlatPark's update automation.
#
# A release that ships Linux carries the .deb as quiet-md_<version>_amd64.deb
# next to the AppImage, an Arch package and the macOS and Windows builds, so
# the exact name is matched and an ambiguous match is an error. Not every
# release ships Linux: upstream cuts desktop-only patches with just the macOS
# and Windows builds (0.2.18 and 0.2.19; its own AUR workflow keeps Arch on the
# last AppImage for the same reason), so releases/latest can have no .deb.
# Take the newest stable release that does carry one.
set -euo pipefail

repo="s1dashu/quiet-md"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30")"

rel="$(jq -c '[.[] | select((.draft or .prerelease) | not)
               | (.tag_name | ltrimstr("v")) as $v
               | select(any(.assets[]; .name == "quiet-md_\($v)_amd64.deb"))]
             | sort_by(.published_at) | last // empty' <<<"$rels")"
[ -n "$rel" ] || { echo "no recent Quiet release carries a Linux .deb" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "quiet-md_${version}_amd64.deb" \
              '[.assets[] | select(.name == $n) | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve Quiet release" >&2
  exit 1
}
echo "resolved Quiet $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"app.deb", url:$u}]}'
