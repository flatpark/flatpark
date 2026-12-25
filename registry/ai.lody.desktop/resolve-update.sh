#!/usr/bin/env bash
# LodyAI/Lody releases every client from one repository: lody-electron-v* tags
# carry the desktop builds, while lody-cli-v*, lody-mobile-v* and the frequent
# mobile-uniffi-* releases are other products, so releases/latest usually points
# at one of those. Walk the list and take the newest desktop release by date.
set -euo pipefail
releases="$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  'https://api.github.com/repos/LodyAI/Lody/releases?per_page=100')"
jq -e '
  [.[] | select(.draft == false and .prerelease == false
                and (.tag_name | test("^lody-electron-v[0-9]+\\.[0-9]+\\.[0-9]+$")))]
  | sort_by(.published_at) | last
  | (.tag_name | ltrimstr("lody-electron-v")) as $v
  | [.assets[] | select(.name == ("Lody-" + $v + "-x86_64.AppImage")) | .browser_download_url] as $x64
  | [.assets[] | select(.name == ("Lody-" + $v + "-arm64.AppImage")) | .browser_download_url] as $arm
  | if ($x64 | length) == 1 and ($arm | length) == 1 then
      {version: $v, releaseDate: (.published_at | split("T")[0]), releaseUrl: .html_url,
       sources: [
         {filename: "lody.AppImage", arch: "x86_64", url: $x64[0]},
         {filename: "lody.AppImage", arch: "aarch64", url: $arm[0]}]}
    else error("newest lody-electron release is missing a Linux AppImage") end
' <<<"$releases"
