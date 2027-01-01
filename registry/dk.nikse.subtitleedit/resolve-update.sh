#!/usr/bin/env bash
# Resolve both architectures from the same stable upstream release.
# Exact filenames exclude alternate formats, variants and checksum files.
set -euo pipefail

repo="SubtitleEdit/subtitleedit"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"

jq -e '
  (.tag_name | ltrimstr("v")) as $v |
  [.assets[] | select(.name == ("SubtitleEdit-Linux-x64.tar.gz"))] as $x |
  [.assets[] | select(.name == ("SubtitleEdit-Linux-ARM64.tar.gz"))] as $a |
  if ($v | length) == 0 or ($x | length) != 1 or ($a | length) != 1 or
     ($x[0].browser_download_url | type) != "string" or
     ($a[0].browser_download_url | type) != "string" then
    error("expected exactly one Linux payload per architecture")
  else {version:$v, releaseDate:(.published_at[:10]), sources:[
    {filename:"subtitleedit.tar.gz", arch:"x86_64", url:$x[0].browser_download_url},
    {filename:"subtitleedit.tar.gz", arch:"aarch64", url:$a[0].browser_download_url}
  ]} end' <<<"$rel"
