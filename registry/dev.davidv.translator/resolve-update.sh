#!/usr/bin/env bash
set -euo pipefail

repo=DavidVentura/offline-translator-qt
headers=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then
    headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

curl -fsSL "${headers[@]}" "https://api.github.com/repos/$repo/releases/latest" |
    jq -e '
      (.tag_name | ltrimstr("v")) as $version
      | [.assets[] | select(.name == "Offline_translator-\($version)-x86_64.AppImage")] as $assets
      | if ($assets | length) != 1 then
          error("expected one Linux x86_64 AppImage for " + .tag_name)
        else
          {version: $version, releaseDate: (.published_at[0:10]),
           sources: [{filename: "offline-translator.AppImage", url: $assets[0].browser_download_url}]}
        end'
