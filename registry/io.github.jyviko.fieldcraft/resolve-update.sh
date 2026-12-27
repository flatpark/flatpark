#!/usr/bin/env bash
# Update resolver for FieldCraft.
#
# Prints the current version and official Debian release asset as JSON on
# stdout:
#   { "version": "0.6.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "fieldcraft.deb", "arch": "x86_64", "url": "..." } ] }
# Logs go to stderr. No hashing — FlatPark downloads the URL and computes the
# extra-data sha256/size. The version is compared against the latest
# <release> in the AppStream metainfo.
set -euo pipefail

repo="tangency-labs/fieldcraft"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# releases/latest is the newest non-prerelease.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

# Upstream publishes the x86_64 .deb under the same name on each release tag.
url_x86_64="$(jq -r '.assets[] | select(.name == "fieldcraft-linux-x86_64.deb") | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url_x86_64" ] || {
  echo "failed to resolve FieldCraft release" >&2
  exit 1
}
echo "resolved FieldCraft $version ($date): $url_x86_64" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"fieldcraft.deb", arch:"x86_64", url:$ux}
   ]}'
