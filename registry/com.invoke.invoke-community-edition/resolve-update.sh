#!/usr/bin/env bash
set -euo pipefail

curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/invoke-ai/launcher/releases/latest |
    jq -e '
        (.tag_name | ltrimstr("v")) as $version |
        (.published_at | split("T")[0]) as $date |
        [.assets[] | select(.name == "Invoke-Community-Edition-\($version).AppImage")
            | .browser_download_url] as $urls |
        if ($urls | length) != 1 then error("expected one versioned Invoke x86_64 AppImage")
        else {version: $version, releaseDate: $date,
              sources: [{filename: "invoke.AppImage", url: $urls[0]}]}
        end'
