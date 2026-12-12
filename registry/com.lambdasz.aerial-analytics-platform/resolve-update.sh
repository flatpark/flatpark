#!/usr/bin/env bash
# Update resolver for Aerial Analytics Platform.
#
# Prints the latest release and its Linux .deb as JSON on stdout:
#   { "version": "2.9.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "aerial-analytics-platform.deb", "url": "..." } ] }
# Logs go to stderr.
set -euo pipefail

repo="Lambdasz/Aerial-Analytics-Platform"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("_amd64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve the release .deb" >&2; exit 1; }
echo "resolved aerial-analytics-platform $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"aerial-analytics-platform.deb", url:$u}]}'
