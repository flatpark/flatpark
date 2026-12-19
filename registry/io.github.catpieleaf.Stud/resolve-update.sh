#!/usr/bin/env bash
# Update resolver for Stud: the latest GitHub release and its x86_64 AppImage.
# Prints { "version", "releaseDate", "sources": [...] } on stdout; logs go to
# stderr. FlatPark reads the sha256/size from the releases API itself.
set -euo pipefail

repo="CatPieLeaf/Stud"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Exact name: the same release also carries a .flatpak bundle, .deb, .rpm,
# tarballs, Arch and Gentoo packages and the AppImage's .zsync file. The
# AppImage's name has no version; the URL does, through the release tag.
url="$(jq -r '.assets[] | select(.name == "Stud-x86_64.AppImage") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve stud release" >&2; exit 1; }
echo "resolved stud $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"stud.AppImage", url:$u}]}'
