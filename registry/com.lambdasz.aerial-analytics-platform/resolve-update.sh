#!/usr/bin/env bash
# Update resolver for Aerial Analytics Platform.
#
# Prints the newest release with a Linux .deb, and the .deb, as JSON on stdout:
#   { "version": "2.9.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "aerial-analytics-platform.deb", "url": "..." } ] }
# Logs go to stderr.
set -euo pipefail

repo="Lambdasz/Aerial-Analytics-Platform"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Newest release that carries the .deb, not releases/latest: upstream releases
# several times a day and a failed release build leaves a release with no
# assets (v2.11.4, v2.12.2), which would fail the sweep until the next one.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30" \
       | jq 'first(.[] | select(.draft == false and .prerelease == false)
                    | select(any(.assets[]; .name | test("_amd64\\.deb$")))) // empty')"
[ -n "$rel" ] || { echo "no recent release carries an amd64 .deb" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("_amd64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve the release .deb" >&2; exit 1; }
echo "resolved aerial-analytics-platform $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"aerial-analytics-platform.deb", url:$u}]}'
