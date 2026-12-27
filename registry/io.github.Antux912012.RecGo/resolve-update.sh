#!/usr/bin/env bash
# Resolve the newest RecGo release that carries the amd64 .deb. Upstream also
# publishes Flatpak-only rebuilds of an existing version (v0.4.0-gnome51), with
# no .deb, so walk the release list instead of taking releases/latest.
set -euo pipefail

repo="Antux912012/RecGo"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30")"

pick="$(jq -c '
  [ .[] | select(.draft == false and .prerelease == false)
        | { version: (.tag_name | ltrimstr("v")),
            date: (.published_at | .[0:10]),
            url: ([.assets[] | select(.name | test("^recgo_.*_amd64\\.deb$")) | .browser_download_url] | first) }
        | select(.url != null) ]
  | first // empty' <<<"$rels")"

[ -n "$pick" ] || { echo "failed to resolve RecGo release" >&2; exit 1; }
version="$(jq -r .version <<<"$pick")"
date="$(jq -r .date <<<"$pick")"
url="$(jq -r .url <<<"$pick")"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "invalid version: $version" >&2; exit 1; }
echo "resolved recgo $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"recgo.deb", url:$u}]}'
