#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/VSCodium/vscodium/releases/latest)"
jq -e '
  (.tag_name | capture("^(?<version>[0-9]+\\.[0-9]+\\.[0-9]+)$").version) as $version |
  def asset($cpu):
    [.assets[] | select(.name == ("vscodium-reh-web-linux-" + $cpu + "-" + $version + ".tar.gz"))] |
    if length == 1 then .[0].browser_download_url else error("expected one Web Host asset for " + $cpu) end;
  {version: $version, releaseDate: .published_at[0:10],
   sources: [{filename: "reh-web.tar.gz", url: asset("x64"), arch: "x86_64"},
             {filename: "reh-web.tar.gz", url: asset("arm64"), arch: "aarch64"}]}
' <<< "$release"
