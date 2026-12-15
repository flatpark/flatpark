#!/usr/bin/env bash
# Update resolver for Forge Runner.
#
# Prints the current version + the x86_64 release tarball as JSON on stdout:
#   { "version": "0.1.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "forge-runner.tar.gz", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting.
set -euo pipefail

repo="LLawli/forge-runner"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Anchored on the name: the sibling .sha256 asset must not match.
url="$(jq -r '.assets[] | select(.name | test("^forge-runner-[0-9][0-9A-Za-z.+-]*-x86_64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url" ] || { echo "failed to resolve Forge Runner release" >&2; exit 1; }
echo "resolved Forge Runner $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"forge-runner.tar.gz", url:$u}]}'
