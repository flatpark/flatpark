#!/usr/bin/env bash
# Resolve both architectures from the same stable upstream release.
# Exact filenames exclude alternate formats, variants and checksum files.
set -euo pipefail

repo="thewh1teagle/vibe"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"

jq -e '
  (.tag_name | ltrimstr("v")) as $v |
  [.assets[] | select(.name == ("vibe_" + $v + "_amd64.deb"))] as $x |
  [.assets[] | select(.name == ("vibe_" + $v + "_arm64.deb"))] as $a |
  if ($v | length) == 0 or ($x | length) != 1 or ($a | length) != 1 or
     ($x[0].browser_download_url | type) != "string" or
     ($a[0].browser_download_url | type) != "string" then
    error("expected exactly one Linux payload per architecture")
  else {version:$v, releaseDate:(.published_at[:10]), sources:[
    {filename:"vibe.deb", arch:"x86_64", url:$x[0].browser_download_url},
    {filename:"vibe.deb", arch:"aarch64", url:$a[0].browser_download_url}
  ]} end' <<<"$rel"
