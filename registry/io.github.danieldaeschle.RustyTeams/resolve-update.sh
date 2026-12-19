#!/usr/bin/env bash
set -euo pipefail

headers=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then
    headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
release=$(curl -fsSL "${headers[@]}" https://api.github.com/repos/danieldaeschle/rusty-teams/releases/latest)

jq -e '
  (.tag_name | ltrimstr("v")) as $version
  | (.published_at | split("T")[0]) as $date
  | [.assets[] | select(.name == ("rusty-teams-" + $version + "-linux-amd64.tar.gz"))] as $matches
  | if ($matches | length) != 1 then
      error("expected one Rusty Teams Linux amd64 tarball")
    else
      {version: $version, releaseDate: $date,
       sources: [{filename: "rusty-teams.tar.gz", url: $matches[0].browser_download_url}]}
    end
' <<< "$release"
