#!/usr/bin/env bash
set -euo pipefail

release=$(curl -fsSL https://api.github.com/repos/diegopn/bellbird/releases/latest)
jq -e '
  . as $r |
  if ($r.draft or $r.prerelease) then error("not a stable release") else . end |
  ($r.tag_name | ltrimstr("v")) as $version |
  def asset($arch):
    [$r.assets[] | select(.name == ("Bellbird-" + $version + "-" + $arch + ".deb"))] |
    if length == 1 then .[0].browser_download_url else error("expected one deb for " + $arch) end;
  {version: $version, releaseDate: ($r.published_at | split("T")[0]),
   sources: [
     {filename: "bellbird.deb", arch: "x86_64", url: asset("amd64")},
     {filename: "bellbird.deb", arch: "aarch64", url: asset("arm64")}
   ]}
' <<< "$release"
