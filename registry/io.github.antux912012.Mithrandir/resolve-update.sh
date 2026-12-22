#!/usr/bin/env bash
set -euo pipefail

repo="Antux912012/mithrandir"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() { jq -r --arg a "$1" '.assets[] | select(.name | test("^mithrandir_.*_" + $a + "\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1; }
url="$(asset amd64)"
url_arm="$(asset arm64)"

[ -n "$version" ] && [ -n "$url" ] && [ -n "$url_arm" ] || { echo "failed to resolve Mithrandir release (amd64 + arm64 .deb)" >&2; exit 1; }
echo "resolved mithrandir $version ($date): $url $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"mithrandir.deb", arch:"x86_64",  url:$u},
     {filename:"mithrandir.deb", arch:"aarch64", url:$ua}
   ]}'
