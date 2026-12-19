#!/usr/bin/env bash
# Update resolver for Sundial: the latest GitHub release and its official
# AppImage. Prints { "version", "releaseDate", "sources": [...] } on stdout;
# logs go to stderr. FlatPark downloads the URL and computes the sha256/size.
set -euo pipefail

repo="GabrieleAncillai/Sundial"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^Sundial-.*-x86_64\\.AppImage$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve sundial release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected exactly one x86_64 AppImage, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved sundial $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"sundial.AppImage", url:$u}]}'
