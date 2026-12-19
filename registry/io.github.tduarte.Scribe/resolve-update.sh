#!/usr/bin/env bash
# Update resolver for Scribe.
#
# Prints the latest release and its FlatPark tarball as JSON on stdout:
#   { "version": "0.2.1", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "scribe-app.tar.xz", "url": "..." } ] }
# Logs go to stderr. No hashing: update-pins reads the asset's digest and size
# from the releases API.
set -euo pipefail

repo="tduarte/Scribe"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Each release carries scribe.flatpak, the single-file bundle for direct
# installs, and scribe-flatpark-x86_64.tar.xz, the /app tree out of the same
# build, published for this package. Only the tarball can be staged here. A
# release without it fails rather than falling back to an older one.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name == "scribe-flatpark-x86_64.tar.xz") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "release $version has no scribe-flatpark-x86_64.tar.xz" >&2; exit 1; }
echo "resolved scribe $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"scribe-app.tar.xz", url:$u}]}'
