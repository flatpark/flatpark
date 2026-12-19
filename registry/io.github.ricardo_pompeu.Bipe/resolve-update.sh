#!/usr/bin/env bash
set -euo pipefail
# Walk the list instead of releases/latest: upstream also publishes the legacy
# POS80 installer kit as stable releases, which can hold "latest" and carry no
# Linux tarball. Only releases with Bipe-linux-x86_64.tar.gz are candidates;
# the newest of those by published_at wins.
asset=Bipe-linux-x86_64.tar.gz
args=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then args=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
curl -fsSL "${args[@]}" 'https://api.github.com/repos/ricardo-pompeu/bipe/releases?per_page=100' |
  jq -e --arg asset "$asset" '
    [.[] | select(.draft == false and .prerelease == false and any(.assets[]; .name == $asset))]
    | if length == 0 then error("No stable release carries \($asset)") else max_by(.published_at) end
    | . as $r | [$r.assets[] | select(.name == $asset)][0] as $a
    | {version: ($r.tag_name | ltrimstr("v")), releaseDate: $r.published_at[:10],
       sources: [{filename: "bipe.tar.gz", arch: "x86_64", url: $a.browser_download_url}]}'
