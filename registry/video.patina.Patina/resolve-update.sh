#!/usr/bin/env bash
# Update resolver for Patina: latest GitHub release and its official Linux
# tarballs for x86_64 and aarch64. Prints JSON on stdout; logs go to stderr.
set -euo pipefail

repo="jzbz/patina"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

asset_url() {
  jq -r --arg n "patina-$tag-linux-$1.tar.gz" \
    '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1
}
url_x86_64="$(asset_url x86_64)"
url_aarch64="$(asset_url aarch64)"

[ -n "$version" ] && [ -n "$url_x86_64" ] && [ -n "$url_aarch64" ] || {
  echo "failed to resolve Patina release" >&2
  exit 1
}
echo "resolved Patina $version ($date): $url_x86_64" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"patina.tar.gz", arch:"x86_64",  url:$ux},
     {filename:"patina.tar.gz", arch:"aarch64", url:$ua}
   ]}'
