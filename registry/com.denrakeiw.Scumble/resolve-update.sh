#!/usr/bin/env bash
# Update resolver for Scumble.
#
# Prints the latest version, release date and the official Linux x86_64
# AppImage as JSON on stdout; logs go to stderr. Hashing and manifest rewriting
# are handled by FlatPark's update automation (the release API's asset digest
# and size are used for the pin).
set -euo pipefail

# The project moved from DenRakEiw/scumble to the scumble-app organization; the
# app's own updater feed (resources/app-update.yml) names this repository.
repo="scumble-app/scumble"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

# releases/latest excludes prereleases and drafts (electron-builder uploads to a
# draft first, which is published once all platforms are in).
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# electron-builder's artifactName is `scumble-${version}.${ext}`; the x86_64
# AppImage carries no arch suffix. Match exactly one asset for this version, so
# a new variant is an error rather than a silent first match.
url="$(jq -r --arg v "$version" '[.assets[] | select(.name == ("scumble-" + $v + ".AppImage")) | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve Scumble release" >&2
  exit 1
}
echo "resolved Scumble $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:("https://github.com/scumble-app/scumble/releases/tag/v" + $v),
    sources:[{filename:"app.AppImage", url:$u}]}'
