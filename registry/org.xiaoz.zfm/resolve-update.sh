#!/usr/bin/env bash
# Update resolver for ZFM.
#
# Prints the current version and the Linux amd64 release tarball as JSON.
# Logs go to stderr. /releases/latest skips pre-releases.
#
# Upstream's published Linux asset is amd64 only (zfm-<version>-linux-amd64.tar.gz).
# The README mentions arm64, but no linux-arm64 archive is uploaded yet, so this
# resolver does not look for one. A release without the amd64 tarball fails here
# instead of pinning something else.
set -euo pipefail

repo="helloxz/zfm"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "zfm-${version}-linux-amd64.tar.gz" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url" ] || { echo "failed to resolve zfm release" >&2; exit 1; }
echo "resolved zfm $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"zfm.tar.gz", url:$u}]}'
