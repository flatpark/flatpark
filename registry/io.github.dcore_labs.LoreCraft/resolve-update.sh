#!/usr/bin/env bash
# Update resolver for LoreCraft.
#
# Prints the current version + the official Linux release tarball as JSON on
# stdout:
#   { "version": "0.3.2", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "lorecraft.tar.gz", "arch": "x86_64", "url": "..." } ] }
# Logs go to stderr. FlatPark downloads the URL and computes the extra-data
# sha256/size at build time. The version is compared against the latest
# <release> in the AppStream metainfo.
set -euo pipefail

repo="dcore-labs/LoreCraft"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# releases/latest is the newest non-prerelease.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

# lorecraft-<tag>-linux-x86_64.tar.gz exactly: excludes the AppImage and the
# macOS/Windows archives of the same release.
url="$(jq -r --arg n "lorecraft-$tag-linux-x86_64.tar.gz" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || {
  echo "failed to resolve LoreCraft release" >&2
  exit 1
}
echo "resolved LoreCraft $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"lorecraft.tar.gz", arch:"x86_64", url:$u}]}'
