#!/usr/bin/env bash
# The latest GitHub release of the app (the catalog-snapshot release is never marked latest).
set -euo pipefail
repo="bartkrauler/Regenschirm"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
jq -e '{
  version: (.tag_name | ltrimstr("v")),
  releaseDate: .published_at[0:10],
  sources: [ (.tag_name | ltrimstr("v")) as $v | .assets as $assets
    | ($assets[] | select(.name == "Regenschirm-v\($v)-linux-x86_64.tar.gz"))
    | {filename: "regenschirm.tar.gz", url: .browser_download_url, arch: "x86_64"} ]
} | select(.sources | length == 1)' <<<"$rel"
