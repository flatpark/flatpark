#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/fastrizwaan/PopcornBox/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  def asset($arch):
    [.assets[] | select(.name == ("popcornbox-" + $version + "-" + $arch + ".tar.gz"))] |
    if length == 1 then .[0].browser_download_url else error("expected one tarball for " + $arch) end;
  if ($version | test("^[0-9]+\\.[0-9]+(\\.[0-9]+)?$")) then
    {version: $version, releaseDate: (.published_at | split("T")[0]),
     sources: [{filename: "popcornbox.tar.gz", url: asset("x86_64"), arch: "x86_64"},
               {filename: "popcornbox.tar.gz", url: asset("aarch64"), arch: "aarch64"}]}
  else error("unexpected version " + $version) end
' <<< "$release"
