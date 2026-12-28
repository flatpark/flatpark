#!/usr/bin/env bash
# Prints the latest stable release and its two tarballs as JSON. Alpha builds are GitHub pre-releases, so
# releases/latest leaves them out.
set -euo pipefail

repo="cgarst/MajesticTab"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg re "^MajesticTab-[0-9.]+-linux-$1\\.tar\\.gz$" \
    '.assets[] | select(.name | test($re)) | .browser_download_url' <<<"$rel"
}
x64="$(asset x86_64)"
arm="$(asset aarch64)"

[ -n "$version" ] && [ -n "$x64" ] && [ -n "$arm" ] || { echo "failed to resolve MajesticTab release" >&2; exit 1; }
echo "resolved MajesticTab $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"majestictab.tar.gz", url:$x, arch:"x86_64"},
     {filename:"majestictab.tar.gz", url:$a, arch:"aarch64"}]}'
