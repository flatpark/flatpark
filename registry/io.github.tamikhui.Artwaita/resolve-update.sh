#!/usr/bin/env bash
# The latest GitHub release of the app (the catalog-snapshot release is never marked latest).
set -euo pipefail
repo="TamikHui/artwaita"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
jq -e '{
  version: (.tag_name | ltrimstr("v")),
  releaseDate: .published_at[0:10],
  sources: [ (.tag_name | ltrimstr("v")) as $v | .assets as $assets | ("x86_64", "aarch64") as $arch
    | ($assets[] | select(.name == "artwaita-\($v)-linux-\($arch).tar.gz"))
    | {filename: "artwaita.tar.gz", url: .browser_download_url, arch: $arch} ]
} | select(.sources | length == 2)' <<<"$rel"
