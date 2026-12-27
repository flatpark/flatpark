#!/usr/bin/env bash
set -euo pipefail
headers=()
[ -z "${GITHUB_TOKEN:-}" ] || headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
release="$(curl -fsSL "${headers[@]}" https://api.github.com/repos/DetachHead/rebased/releases/latest)"
jq -e '
  . as $release |
  {version: .tag_name, releaseDate: (.published_at | split("T")[0]), releaseUrl: .html_url,
   sources: [ ([["x86_64", "rebased.tar.gz"], ["aarch64", "rebased-aarch64.tar.gz"]][] ) as $pair |
     ([$release.assets[] | select(.name == $pair[1])] | if length == 1 then .[0] else error("missing or ambiguous asset: " + $pair[1]) end) |
     {filename: "rebased.tar.gz", url: .browser_download_url, arch: $pair[0]} ]}
' <<<"$release"
