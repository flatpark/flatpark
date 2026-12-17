#!/usr/bin/env bash
# Update resolver for PM Light: prints the latest release and its Linux .deb as JSON on stdout,
#   { "version": "0.3.0", "releaseDate": "YYYY-MM-DD", "sources": [ { "filename": "pm-light.deb", "url": "..." } ] }
# Logs go to stderr. FlatPark downloads the URL and records its sha256 and size.
set -euo pipefail

repo="koval01/pm-light"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Upstream marks every 0.x release a pre-release, so /releases/latest finds none: take the newest that is not a draft.
# Newest by published_at, not list position: the API orders by tag creation, so a re-cut can list after its successor.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=10" \
  | jq 'map(select(.draft | not)) | sort_by(.published_at) | last')"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux x64 .deb is the one asset named pm-light-v<version>-linux-x64.deb.
url="$(jq -r '.assets[] | select(.name | test("-linux-x64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve the PM Light release" >&2; exit 1; }
echo "resolved PM Light $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"pm-light.deb", url:$u}]}'
