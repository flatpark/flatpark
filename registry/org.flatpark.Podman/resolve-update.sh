#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/podman-container-tools/podman/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  (.published_at | split("T")[0]) as $date |
  def source($arch; $upstream_arch):
    [.assets[] | select(.name == ("podman-remote-static-linux_" + $upstream_arch + ".tar.gz"))] |
    if length == 1 and (.[0].browser_download_url | type == "string" and length > 0) then
      {filename: "podman-remote.tar.gz", arch: $arch, url: .[0].browser_download_url}
    else error("expected one static Linux Podman client for " + $arch) end;
  if ($version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) and ($date | length > 0) then
    {version: $version, releaseDate: $date, releaseUrl: .html_url,
     sources: [source("x86_64"; "amd64"), source("aarch64"; "arm64")]}
  else error("missing or invalid Podman release metadata") end
' <<< "$release"
