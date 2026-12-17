#!/usr/bin/env bash
# Update resolver for Immich-Go GUI.
#
# Prints the latest stable release and its Linux x86_64 AppImage as JSON on
# stdout:
#   { "version": "...", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "immich-go-gui.AppImage", "url": "..." } ] }
# Logs go to stderr. FlatPark downloads the URL and computes the extra-data
# sha256/size at build time. The version is compared against the latest
# <release> in the AppStream metainfo.
set -euo pipefail

repo="shitan198u/immich-go-gui"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
release_url="$(jq -r '.html_url' <<<"$rel")"
# Exact name: the release also carries a .deb, .rpm, a portable tarball and
# checksums; anchor on the version so none of them can match.
url="$(jq -r --arg name "Immich-Go-GUI-${version}-x86_64.AppImage" \
        '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve immich-go-gui release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected exactly one x86_64 AppImage, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved immich-go-gui $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg r "$release_url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r,
    sources:[{filename:"immich-go-gui.AppImage", url:$u}]}'
