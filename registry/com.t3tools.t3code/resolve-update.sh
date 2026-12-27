#!/usr/bin/env bash
set -euo pipefail
headers=()
if [ -n "${GITHUB_TOKEN:-}" ]; then headers=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
release="$(curl -fsSL --retry 3 "${headers[@]}" https://api.github.com/repos/pingdotgg/t3code/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  [.assets[] | select(.name == ("T3-Code-" + $version + "-amd64.deb")) | .browser_download_url] as $x64 |
  [.assets[] | select(.name == ("T3-Code-" + $version + "-arm64.deb")) | .browser_download_url] as $arm |
  if ($version | length) > 0 and ($x64 | length) == 1 and ($arm | length) == 1 then
    {version:$version, releaseDate:(.published_at | split("T")[0]), sources:[
      {filename:"t3code.deb",arch:"x86_64",url:$x64[0]},
      {filename:"t3code.deb",arch:"aarch64",url:$arm[0]}]}
  else error("latest release is missing a Linux Debian package") end
' <<<"$release"
