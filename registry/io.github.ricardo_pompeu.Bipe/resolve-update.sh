#!/usr/bin/env bash
set -euo pipefail
args=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then args=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
curl -fsSL "${args[@]}" https://api.github.com/repos/ricardo-pompeu/bipe/releases?per_page=100 |
  jq -e '
    [.[] | select(.draft == false and .prerelease == false)] | max_by(.published_at) as $r | [$r.assets[] | select(.name == "Bipe-linux-x86_64.tar.gz")] |
    if length != 1 then error("Expected one Bipe-linux-x86_64.tar.gz release asset")
    else {version: ($r.tag_name | ltrimstr("v")), releaseDate: $r.published_at[:10],
          sources: [{filename: "bipe.tar.gz", arch: "x86_64", url: .[0].browser_download_url}]}
    end'
