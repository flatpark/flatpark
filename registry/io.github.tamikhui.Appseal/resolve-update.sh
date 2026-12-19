#!/usr/bin/env bash
# Update resolver for Appseal.
#
# Prints the latest release as JSON on stdout (logs go to stderr):
#   { "version": "1.0.1", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "appseal.tar.gz", "arch": "x86_64", "url": "..." }, ... ] }
# No hashing and no file changes: FlatPark reads each asset's digest and size
# from the GitHub releases API.
set -euo pipefail

repo="TamikHui/Appseal"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

# Each release has one installed-tree archive per architecture, named
# appseal-<version>-<arch>.tar.gz (next to the .flatpak bundles, which are not
# used here).
url_for() {
  jq -r --arg a "$1" '.assets[] | select(.name | test("^appseal-.*-" + $a + "\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1
}
x86_url="$(url_for x86_64)"
arm_url="$(url_for aarch64)"

[ -n "$version" ] && [ -n "$x86_url" ] && [ -n "$arm_url" ] || { echo "failed to resolve appseal release" >&2; exit 1; }
echo "resolved appseal $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg x "$x86_url" --arg a "$arm_url" \
  '{version:$v, releaseDate:$d, sources:[
      {filename:"appseal.tar.gz", arch:"x86_64",  url:$x},
      {filename:"appseal.tar.gz", arch:"aarch64", url:$a}]}'
