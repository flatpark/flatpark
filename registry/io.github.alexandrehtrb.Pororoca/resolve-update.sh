#!/usr/bin/env bash
# Update resolver for Pororoca.
#
# Prints the current version + the amd64 .deb as JSON on stdout:
#   { "version": "4.0.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "pororoca.deb", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark reads the
# asset's digest and size from the releases API. The version is compared
# against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="alexandrehtrb/Pororoca"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Exact name: the same release carries the portable zips, the RHEL and SUSE
# .rpm files, the macOS and Windows builds and the Pororoca.Test NuGet package.
# The .deb is used rather than the linux-x64 portable zip because the portable
# build keeps its user data beside the executable, which is read-only here.
url="$(jq -r --arg v "$version" '.assets[] | select(.name == "Pororoca_\($v)_amd64.deb") | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Pororoca release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected exactly one amd64 .deb, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved pororoca $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"pororoca.deb", url:$u}]}'
