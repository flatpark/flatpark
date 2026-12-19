#!/usr/bin/env bash
# Resolve the latest stable Ardia Linux x86_64 tarball.
#
# The resolver only discovers URLs and release metadata. FlatPark's
# update-pins.mjs downloads the archive and computes its sha256 and size.
set -euo pipefail

repo="ardia-browser/ardia"
api="https://api.github.com/repos/$repo/releases/latest"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api")"
tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

x86_64="$(jq -r --arg name "Ardia-${version}-linux-x64.tar.xz" \
    '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel" | head -n1)"
[ -n "$version" ] && [ -n "$x86_64" ] \
    || { echo "latest release has no Ardia Linux x86_64 tarball" >&2; exit 1; }

echo "resolved Ardia $version ($date)" >&2
jq -n --arg v "$version" --arg d "$date" --arg x "$x86_64" \
    '{version:$v, releaseDate:$d, sources:[
      {filename:"ardia-x86_64.tar.xz", url:$x}
    ]}'
