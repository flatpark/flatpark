#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL --max-time 30 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/antonreshetov/image-optimizer/releases/latest)"

jq -e '
  (.tag_name | ltrimstr("v")) as $version
  | (.published_at[0:10]) as $date
  | [.assets[] | select(.name == "image-optimizer-\($version)-linux-amd64.snap")] as $assets
  | if ($assets | length) != 1 then error("Expected one Linux amd64 Snap")
    else {
      version: $version,
      releaseDate: $date,
      sources: [{filename: "image-optimizer.snap", arch: "x86_64",
                 url: $assets[0].browser_download_url, size: $assets[0].size}]
    } end
' <<<"$release"
