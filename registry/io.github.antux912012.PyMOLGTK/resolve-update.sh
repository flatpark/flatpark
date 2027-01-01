#!/usr/bin/env bash
set -euo pipefail

repo="Antux912012/Pymol-gtk"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^io\\.github\\.antux912012\\.(SilMOriL|PyMOLGTK)-flatpak-x86_64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "invalid version: $version" >&2; exit 1; }
[ -n "$url" ] || { echo "failed to resolve SilMOriL Flatpak archive release asset" >&2; exit 1; }
echo "resolved silmoril $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"pymol-gtk-flatpak.tar.gz", url:$u}]}'
