#!/usr/bin/env bash
# Update resolver for AlterSend.
#
# Prints the current version + the Linux x86_64 AppImage as JSON on stdout:
#   { "version": "2.0.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "altersend.AppImage", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="denislupookov/altersend"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# releases/latest excludes prereleases and drafts, so this tracks the stable
# channel.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux x86_64 build is `AlterSend-x86_64.AppImage`. Matched on the full
# asset name rather than a suffix, so the same release's -arm64.AppImage can
# never be picked by sort order.
url="$(jq -r '.assets[] | select(.name == "AlterSend-x86_64.AppImage") | .browser_download_url' <<<"$rel" | head -n1)"
arm64_url="$(jq -r '.assets[] | select(.name == "AlterSend-arm64.AppImage") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] && [ -n "$arm64_url" ] || { echo "failed to resolve altersend release" >&2; exit 1; }
echo "resolved altersend $version ($date): $url, $arm64_url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg a "$arm64_url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"altersend.AppImage", arch:"x86_64", url:$u}, {filename:"altersend.AppImage", arch:"aarch64", url:$a}]}'
