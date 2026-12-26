#!/usr/bin/env bash
set -euo pipefail

release=$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/IAHispano/Applio-App/releases/latest)

jq -e '
  (.tag_name | ltrimstr("v")) as $version
  | (.published_at | split("T")[0]) as $date
  | [.assets[] | select(.name == ("Applio_" + $version + "_amd64.deb"))] as $debs
  | if ($debs | length) != 1 then error("Expected one Applio amd64 Debian asset") else
      {version: $version, releaseDate: $date,
       sources: [{filename: "applio.deb", url: $debs[0].browser_download_url}]}
    end
' <<< "$release"
