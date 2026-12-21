#!/usr/bin/env bash
# Update resolver for Negs.
#
# Upstream marks every release as a pre-release, so releases/latest finds
# none: walk the list instead. Among the releases that carry the official
# x86_64 Linux archive, take the highest version number, not the list
# position. Releases before 0.8.0 have no such archive and are skipped by
# the asset match. There is no aarch64 Linux archive.
# Prints JSON on stdout:
#   { "version": "0.22.1", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "negs.tar.gz", "url": "..." } ] }
set -euo pipefail

repo="noahhaasis/negs"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  [ .[] | select(.draft | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | . as $r
        | .assets[]
        | select(.name | test("^negs-[0-9][0-9.]*-linux-x86_64\\.tar\\.gz$"))
        | { published: $r.published_at,
            html: $r.html_url,
            ver: ($r.tag_name | ltrimstr("v")),
            url: .browser_download_url } ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
url="$(jq -r '.url // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Negs release" >&2; exit 1; }
echo "resolved Negs $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg u "$url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[{filename:"negs.tar.gz", url:$u}]}'
