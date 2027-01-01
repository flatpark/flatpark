#!/usr/bin/env bash
set -euo pipefail
repo=bouzidima10/DiskMark
args=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then args=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
curl -fsSL --retry 3 "${args[@]}" "https://api.github.com/repos/$repo/releases/latest" |
  jq -e '
    . as $rel | (.tag_name | ltrimstr("v")) as $v |
    {version:$v,releaseDate:(.published_at[0:10]),
     sources:[("x86_64","aarch64") as $arch |
       $rel.assets[] | select(.name == ("DiskMark-"+$v+"-"+$arch+".tar.gz")) |
       {filename:"diskmark.tar.gz",arch:$arch,url:.browser_download_url}]} |
    if (.sources | length) == 2 then . else error("Missing release archive") end'
