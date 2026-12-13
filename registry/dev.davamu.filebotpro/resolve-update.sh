#!/usr/bin/env bash
# Update resolver for FileBot Pro.
#
# Upstream publishes every release on GitHub with a portable Linux zip named
# FileBot Pro-<version>-linux-portable.zip, beside .deb and .rpm packages of
# the same build:
#
#   https://github.com/davamudev/filebot-pro/releases/download/v1.5.0/FileBot-Pro-1.5.0-linux-portable.zip
#
# releases/latest is the newest non-prerelease, so the weekly "data"
# prereleases are skipped without a pattern of their own. The asset name is
# matched tightly (anchored, with the version and extension), and a missing
# asset fails here rather than settling on an older release.
#
# Prints:
#   { "version": "1.5.0", "releaseDate": "2026-11-26", "sources": [
#       { "filename": "filebot-pro.zip", "url": "..." }
#   ] }
# Only an x86_64 Linux build is published, so only x86_64 is packaged.
#
# Logs go to stderr. No hashing, no manifest rewriting - FlatPark downloads the
# URL and computes the extra-data sha256/size at build time; GitHub release
# assets carry a digest and a size in the API, so the re-pin needs no download.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

repo="davamudev/filebot-pro"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
url="$(jq -r '.assets[] | select(.name | test("^FileBot-Pro-[0-9.]+-linux-portable\\.zip$")) | .browser_download_url' <<<"$rel" | head -n1)"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

[ -n "$version" ] && [ -n "$url" ] || { echo "no portable Linux zip in $repo's latest release" >&2; exit 1; }

echo "resolved FileBot Pro $version: $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"filebot-pro.zip", url:$u}]}'