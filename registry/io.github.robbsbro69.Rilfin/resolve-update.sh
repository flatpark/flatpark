#!/usr/bin/env bash
# Update resolver for Rilfin. Prints the latest release and its prebuilt Flatpak
# app tree as JSON on stdout; logs go to stderr.
set -euo pipefail

repo="robbsbro69/rilfin"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[]
    | select(.name | test("^Rilfin-[0-9.]+-x86_64-flatpak-tree\\.tar\\.xz$"))
    | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve a Rilfin Flatpak tree" >&2; exit 1; }
echo "resolved Rilfin $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"Rilfin-flatpak-tree.tar.xz", url:$u, arch:"x86_64"}]}'
