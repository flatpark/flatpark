#!/usr/bin/env bash
# Update resolver for Hydra Launcher.
#
# Prints the newest release that has the amd64 .deb, and the .deb, as JSON on
# stdout. Logs go to stderr. FlatPark reads the asset's digest and size from the
# releases API.
#
# Walks the release list instead of releases/latest: some releases carry no
# Linux build (v5.0.1 has only the update manifest), and the .deb's name has the
# build's commit in it (Hydra-Neo-5.0.2-0439e44-amd64.deb), so it is matched by
# pattern against the release's own version.
set -euo pipefail

repo="hydralauncher/hydra"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30")"

# Exact pattern: the release also carries the AppImage and the Windows zip.
# Newest by published_at, not list position (the API orders by tag creation).
pick="$(jq -c 'first(sort_by(.published_at) | reverse | .[]
                 | select(.draft == false and .prerelease == false)
                 | (.tag_name | ltrimstr("v")) as $v
                 | . as $r
                 | .assets[]
                 | select(.name | test("^Hydra-Neo-" + ($v | gsub("\\."; "\\.")) + "-[0-9a-f]+-amd64\\.deb$"))
                 | {version: $v, date: ($r.published_at[:10]), url: .browser_download_url}) // empty' <<<"$rels")"

[ -n "$pick" ] || { echo "no recent Hydra release has an amd64 .deb" >&2; exit 1; }
version="$(jq -r .version <<<"$pick")"
date="$(jq -r .date <<<"$pick")"
url="$(jq -r .url <<<"$pick")"
echo "resolved hydra $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"hydra.deb", url:$u}]}'
