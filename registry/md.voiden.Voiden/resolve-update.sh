#!/usr/bin/env bash
# Update resolver for Voiden.
#
# Prints the current version + the Linux x86_64 .deb as JSON on stdout:
#   { "version": "2.3.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "voiden.deb", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="VoidenHQ/voiden"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Newest app release that is not a prerelease or draft; upstream also runs a
# beta channel, which this deliberately does not follow. Not releases/latest:
# the repo also publishes other components (runner-v*, mcp-v*) as releases,
# and one of those can be "latest". App releases are tagged v<version>.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=50" |
    jq -c 'map(select(.draft | not) | select(.prerelease | not)
               | select(.tag_name | test("^v[0-9]"))) | first // empty')"
[ -n "$rel" ] || { echo "no stable v* release in the last 50" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Anchor on the exact `voiden_<version>_amd64.deb` name: the same release also
# carries an .rpm, an AppImage and macOS zips.
url="$(jq -r --arg v "$version" '.assets[] | select(.name == "voiden_\($v)_amd64.deb") | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve voiden release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected exactly one amd64 .deb asset, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved voiden $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"voiden.deb", url:$u}]}'
