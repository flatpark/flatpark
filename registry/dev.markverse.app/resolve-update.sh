#!/usr/bin/env bash
# Update resolver for MarkVerse.
#
# Prints the latest version, release date and the official Linux x86_64
# tarball as JSON on stdout; logs go to stderr. Hashing and manifest rewriting
# are handled by FlatPark's update automation.
#
# Each release carries the tarball as MarkVerse-v<version>-linux-x64.tar.gz
# next to the macOS and Windows builds, so the exact name is matched and a
# missing or ambiguous match is an error.
set -euo pipefail

repo="markverse-app/markverse"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "MarkVerse-v${version}-linux-x64.tar.gz" \
              '[.assets[] | select(.name == $n) | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve MarkVerse release" >&2
  exit 1
}
echo "resolved MarkVerse $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"markverse.tar.gz", url:$u}]}'
