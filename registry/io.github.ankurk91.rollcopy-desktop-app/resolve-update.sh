#!/usr/bin/env bash
# Update resolver for Rollcopy.
#
# Prints the latest version, release date and the developer's portable Linux
# tarball as JSON on stdout; logs go to stderr. Each release also carries a
# .deb, an AppImage and SHA256SUMS; the tarball is matched by its exact
# versioned name. releases/latest skips drafts and prereleases.
set -euo pipefail

repo="ankurk91/rollcopy-desktop-app"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "rollcopy-${version}-x86_64.tar.gz" \
        '[.assets[] | select(.name == $n) | .browser_download_url]
         | if length == 1 then .[0] else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve the Rollcopy release (no rollcopy-${version}-x86_64.tar.gz?)" >&2
  exit 1
}
echo "resolved Rollcopy $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"rollcopy.tar.gz", url:$u}]}'
