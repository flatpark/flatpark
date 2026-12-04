#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/fish-shell/fish-shell/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  (.published_at | split("T")[0]) as $date |
  def source($arch):
    [.assets[] | select(.name == ("fish-" + $version + "-linux-" + $arch + ".tar.xz"))] |
    if length == 1 and (.[0].browser_download_url | type == "string" and length > 0) then
      {filename: "fish.tar.xz", arch: $arch, url: .[0].browser_download_url}
    else error("expected one standalone Linux asset for " + $arch) end;
  if ($version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) and ($date | length > 0) then
    {version: $version, releaseDate: $date, sources: [source("x86_64"), source("aarch64")]}
  else error("missing or invalid fish release metadata") end
' <<< "$release"
