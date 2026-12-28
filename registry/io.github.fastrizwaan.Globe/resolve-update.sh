#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/fastrizwaan/Globe/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  def asset($arch):
    [.assets[] | select(.name == ("globe-" + $version + "-" + $arch + ".tar.xz"))] |
    if length == 1 then .[0].browser_download_url else error("expected one tarball for " + $arch) end;
  if ($version | test("^[0-9]+\\.[0-9]+(\\.[0-9]+)?$")) then
    {version: $version, releaseDate: (.published_at | split("T")[0]),
     sources: [("x86_64", "aarch64") as $arch | {filename: "globe.tar.xz", url: asset($arch), arch: $arch}]}
  else error("unexpected version " + $version) end
' <<< "$release"
