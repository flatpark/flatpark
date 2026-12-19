#!/usr/bin/env bash
# Update resolver for NVGram.
set -euo pipefail

repo="ashu-choudhury/NvGram"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=20" \
      | jq -c '[.[] | select((.draft | not) and (.prerelease | not) and (.tag_name | test("^v[0-9]")))] | .[0] // empty')"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url_x64="$(jq -r '.assets[] | select(.name | test("linux-x86_64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name | test("linux-aarch64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ "$version" != "null" ] || { echo "failed to resolve NVGram version" >&2; exit 1; }
[ -n "$url_x64" ] || { echo "no x86_64 tarball in release $version" >&2; exit 1; }
[ -n "$url_arm" ] || { echo "no aarch64 tarball in release $version" >&2; exit 1; }

echo "resolved NVGram $version ($date): $url_x64" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x64" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"nvgram.tar.gz", arch:"x86_64", url:$ux}, {filename:"nvgram.tar.gz", arch:"aarch64", url:$ua}]}'
