#!/usr/bin/env bash
# Update resolver for Petal.
#
# Prints the newest release + the x86_64 app-tree tarball as JSON on stdout:
#   { "version": "0.1.0-alpha.2", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "petal-app.tar.xz", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting: update-pins reads the
# asset's digest and size from the releases API.
set -euo pipefail

repo="frandavid100/petal"
asset='^Petal-.+-flatpark-x86_64\\.tar\\.xz$'

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Petal's releases are prereleases for now (0.1.0-alpha.N), which releases/latest
# skips, so this reads the release list. Only a release that carries the
# FlatPark tarball counts; of those, the most recently published wins.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=20" |
      jq -c "[.[] | select(.draft | not) | select(any(.assets[]; .name | test(\"$asset\")))]
             | sort_by(.published_at) | last // empty")"
[ -n "$rel" ] || { echo "no petal release carries a -flatpark-x86_64.tar.xz asset" >&2; exit 1; }

jq "{version: (.tag_name | ltrimstr(\"v\")),
     releaseDate: .published_at[:10],
     sources: [{filename: \"petal-app.tar.xz\",
                url: (first(.assets[] | select(.name | test(\"$asset\"))) | .browser_download_url)}],
     releaseUrl: .html_url}" <<<"$rel"
