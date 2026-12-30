#!/usr/bin/env bash
# Update resolver for Petal.
#
# Prints the newest release + its app-tree tarball per arch as JSON on stdout:
#   { "version": "0.1.0-alpha.4", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "petal-app.tar.xz", "arch": "x86_64",  "url": "..." },
#                  { "filename": "petal-app.tar.xz", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting: update-pins reads the
# asset's digest and size from the releases API.
set -euo pipefail

repo="frandavid100/petal"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Petal's releases are prereleases for now (0.1.0-alpha.N), which releases/latest
# skips, so this reads the release list. Only a release that carries the
# FlatPark tarball for both arches counts, so they always move together; of
# those, the most recently published wins.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=20" |
      jq -c 'def has($arch): any(.assets[]; .name | test("^Petal-.+-flatpark-\($arch)\\.tar\\.xz$"));
             [.[] | select(.draft | not) | select(has("x86_64") and has("aarch64"))]
             | sort_by(.published_at) | last // empty')"
[ -n "$rel" ] || { echo "no petal release carries the -flatpark- tarball for both arches" >&2; exit 1; }

jq 'def url($arch): first(.assets[] | select(.name | test("^Petal-.+-flatpark-\($arch)\\.tar\\.xz$")))
                    | .browser_download_url;
    {version: (.tag_name | ltrimstr("v")),
     releaseDate: .published_at[:10],
     sources: [{filename: "petal-app.tar.xz", arch: "x86_64",  url: url("x86_64")},
               {filename: "petal-app.tar.xz", arch: "aarch64", url: url("aarch64")}],
     releaseUrl: .html_url}' <<<"$rel"
