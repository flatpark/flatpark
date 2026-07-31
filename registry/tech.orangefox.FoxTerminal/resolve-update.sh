#!/usr/bin/env bash
# Update resolver for FoxTerminal.
#
# Prints the current version + the Linux x86_64 tarball as JSON on stdout:
#   { "version": "0.4.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "foxterminal.tar.gz", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# FoxTerminal is hosted on GitLab, so this reads the GitLab Releases API rather
# than GitHub's; the project is public and the endpoint needs no token. Each
# release links one asset, the tarball published to the project's generic
# package registry.
set -euo pipefail

project="OrangeFox%2Fmisc%2FFoxTerminal"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL "https://gitlab.com/api/v4/projects/$project/releases?per_page=1" | jq '.[0]')"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.released_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets.links[] | select(.name | test("^foxterminal-.*-x86_64\\.tar\\.gz$")) | .url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve foxterminal release" >&2; exit 1; }
echo "resolved foxterminal $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"foxterminal.tar.gz", url:$u}]}'
