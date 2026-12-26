#!/usr/bin/env bash
# FlatPark tracks the community installer. Game Jolt updates the client itself.
set -euo pipefail

repo=jedace07/com.gamejolt.GameJolt
curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/$repo/releases/latest" |
    jq -e '
        (.tag_name | ltrimstr("v")) as $version
        | [.assets[] | select(.name == "game-jolt-installer-\($version).tar.gz")] as $assets
        | if ($assets | length) != 1 or $assets[0].size <= 0 then
            error("Expected one installer archive for \(.tag_name)")
          else
            {version: $version, releaseDate: .published_at[:10],
             sources: [{filename: "game-jolt-installer.tar.gz", arch: "x86_64",
                        url: $assets[0].browser_download_url, size: $assets[0].size}]}
          end'
