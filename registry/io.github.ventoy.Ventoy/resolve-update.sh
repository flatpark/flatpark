#!/usr/bin/env bash
set -euo pipefail

headers=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then
    headers+=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
curl -fsSL "${headers[@]}" https://api.github.com/repos/ventoy/Ventoy/releases/latest |
    jq -e '
      (.tag_name | ltrimstr("v")) as $version |
      (.published_at[0:10]) as $date |
      [.assets[] | select(.name == ("ventoy-" + $version + "-linux.tar.gz"))] as $assets |
      if ($assets | length) != 1 then error("Expected one Ventoy Linux tarball")
      else {
        version: $version,
        releaseDate: $date,
        sources: [{filename: "ventoy-linux.tar.gz", url: $assets[0].browser_download_url}]
      } end'
