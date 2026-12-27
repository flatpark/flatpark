#!/usr/bin/env bash
# Update resolver for mise (the shared extension org.flatpark.Mise).
# Follows upstream's latest stable release and pins its static musl
# archives; update-pins takes sha256 and size from the assets' digests.
# Branch 1 doesn't follow mise's version: a mise release that breaks apps
# using the extension needs a new branch, not a pin bump here.
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/jdx/mise/releases/latest)"
jq -e '
  .tag_name as $tag |
  ($tag | ltrimstr("v")) as $version |
  (.published_at | split("T")[0]) as $date |
  def source($arch; $upstream):
    [.assets[] | select(.name == ("mise-" + $tag + "-linux-" + $upstream + "-musl.tar.xz"))] |
    if length == 1 and (.[0].browser_download_url | type == "string" and length > 0) then
      {filename: "mise.tar.xz", arch: $arch, url: .[0].browser_download_url}
    else error("expected one static Linux archive for " + $arch) end;
  if ($tag | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) and ($date | length > 0) then
    {version: $version, releaseDate: $date, releaseUrl: .html_url,
     sources: [source("x86_64"; "x64"), source("aarch64"; "arm64")]}
  else error("missing or invalid mise release metadata") end
' <<< "$release"
