#!/usr/bin/env bash
# Update resolver for Parkland.
#
# Prints the latest release and its two binaries as JSON on stdout:
#   { "version": "0.1.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "org.flatpark.Parkland", "arch": "x86_64", "url": "..." }, ... ] }
# Logs go to stderr. No hashing: update-pins reads each asset's digest and
# size from the releases API. Fails when either arch's binary is missing
# instead of settling on an older release.
set -euo pipefail

repo="flatpark/parkland"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The assets are org.flatpark.Parkland-x86_64, org.flatpark.Parkland-aarch64
# and SHA256SUMS; match the exact names.
asset_url() { jq -r --arg n "org.flatpark.Parkland-$1" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1; }
url_x86_64="$(asset_url x86_64)"
url_aarch64="$(asset_url aarch64)"

[ -n "$version" ] && [ -n "$url_x86_64" ] && [ -n "$url_aarch64" ] || {
    echo "failed to resolve a flatpark/parkland release with both binaries" >&2; exit 1; }
echo "resolved Parkland $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"org.flatpark.Parkland", arch:"x86_64",  url:$ux},
     {filename:"org.flatpark.Parkland", arch:"aarch64", url:$ua}]}'
