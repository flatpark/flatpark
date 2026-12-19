#!/usr/bin/env bash
# Update resolver for Love Iwara (FoxSensei001/LoveIwara, formerly i_iwara).
#
# Prints the latest release and its Linux asset as JSON on stdout. Logs go to
# stderr. No hashing; update-pins reads digest and size from the releases API.
# Tags are plain versions ("0.9.0"); the Linux asset is
# i_iwara-linux-<version>.tar.gz.zip (x86_64 only).
set -euo pipefail

repo="FoxSensei001/LoveIwara"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "i_iwara-linux-$version.tar.gz.zip" \
  '[.assets[] | select(.name == $n)] |
  if length == 1 then .[0].browser_download_url else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Love Iwara release" >&2; exit 1; }
echo "resolved Love Iwara $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"loveiwara.zip", url:$u}]}'
