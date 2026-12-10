#!/usr/bin/env bash
# Update resolver for njMule.
#
# Prints the current version + the x86_64 and aarch64 Linux tarballs as JSON on
# stdout:
#   { "version": "0.8.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [
#       { "filename": "njmule.tar.xz", "arch": "x86_64", "url": "..." },
#       { "filename": "njmule.tar.xz", "arch": "aarch64", "url": "..." }
#     ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URLs and computes extra-data sha256/size at build time.
set -euo pipefail

repo="njMule/njMule"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

# Match the desktop+engine tarballs exactly so `-linux-x64-static.tar.xz`
# (headless musl build) and .deb/.rpm/.flatpak assets are excluded.
url_x64="$(jq -r '.assets[] | select(.name | test("^njmule-.*-linux-x64\\.tar\\.xz$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm64="$(jq -r '.assets[] | select(.name | test("^njmule-.*-linux-arm64\\.tar\\.xz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url_x64" ] || { echo "failed to resolve njMule x86_64 release" >&2; exit 1; }
[ -n "$url_arm64" ] || { echo "failed to resolve njMule aarch64 release" >&2; exit 1; }

echo "resolved njMule $version ($date): x86_64=$url_x64 aarch64=$url_arm64" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x64" --arg ua "$url_arm64" \
  '{version:$v, releaseDate:$d, sources:[{filename:"njmule.tar.xz", arch:"x86_64", url:$u}, {filename:"njmule.tar.xz", arch:"aarch64", url:$ua}]}'
