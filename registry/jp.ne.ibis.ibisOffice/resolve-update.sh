#!/usr/bin/env bash
# Update resolver for ibisOffice: the latest GitHub release and its x86_64
# AppImage. Prints { "version", "releaseDate", "sources": [...] } on stdout;
# logs go to stderr. FlatPark reads the asset's digest and size itself.
set -euo pipefail

repo="ibisjp/ibis-office"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "ibisOffice-$version-Linux.AppImage" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve ibisOffice release" >&2; exit 1; }
echo "resolved ibisOffice $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"ibisoffice.AppImage", url:$u}]}'
