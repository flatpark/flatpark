#!/usr/bin/env bash
# Update resolver for Kova: prints the latest stable release and its x86_64
# .deb as JSON on stdout; logs go to stderr. FlatPark computes sha256/size.
set -euo pipefail

repo="KovaMD/Kova"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# releases/latest excludes prereleases.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The versioned `Kova_<version>_amd64.deb`, not the unversioned Kova_Linux.deb
# copy, so the pinned URL names the release it belongs to.
url="$(jq -r --arg v "$version" '.assets[] | select(.name == "Kova_\($v)_amd64.deb") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve kova release" >&2; exit 1; }
echo "resolved kova $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"kova.deb", arch:"x86_64", url:$u}]}'
