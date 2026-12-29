#!/usr/bin/env bash
set -euo pipefail
release=$(curl -fsSL https://api.github.com/repos/diegopn/ovenbird/releases/latest)
jq -e '
  . as $r |
  if ($r.draft or $r.prerelease) then error("not a stable release") else . end |
  def asset($arch):
    [$r.assets[] | select(.name | test("^ovenbird_.*_" + $arch + "(-[0-9a-f]+)?\\.deb$"))] |
    if length == 1 then .[0].browser_download_url else error("expected one deb for " + $arch) end;
  {version: ($r.tag_name | ltrimstr("v")),
   releaseDate: ($r.published_at | split("T")[0]),
   sources: [
     {filename: "ovenbird.deb", arch: "x86_64", url: asset("amd64")},
     {filename: "ovenbird.deb", arch: "aarch64", url: asset("arm64")}
   ]}
' <<< "$release"
