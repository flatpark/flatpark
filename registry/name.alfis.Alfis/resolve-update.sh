#!/usr/bin/env bash
set -euo pipefail

release=$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/Revertron/Alfis/releases/latest)
jq -e '
    .tag_name as $tag
    | [.assets[] | select(.name == ("alfis-linux-amd64-" + $tag + ".zip"))] as $assets
    | if ($assets | length) != 1 then error("expected one Alfis Linux amd64 GUI ZIP") else
        {version: ($tag | ltrimstr("v")), releaseDate: .published_at[0:10],
         sources: [{filename: "alfis.zip", arch: "x86_64", url: $assets[0].browser_download_url}]}
      end
' <<< "$release"
