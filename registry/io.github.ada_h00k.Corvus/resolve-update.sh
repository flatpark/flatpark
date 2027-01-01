#!/usr/bin/env bash
set -euo pipefail
# Upstream attaches the FlatPark archive for x86_64 and aarch64 to every
# release: corvus-linux-<arch>-flatpark.tar.gz.
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/ada-h00k/Corvus/releases/latest)"
jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  .assets as $assets |
  {version: $version, releaseDate: (.published_at | split("T")[0]),
   releaseUrl: ("https://github.com/ada-h00k/Corvus/releases/tag/v" + $version),
   sources: ["x86_64", "aarch64" | . as $arch |
     [$assets[] | select(.name == ("corvus-linux-" + $arch + "-flatpark.tar.gz"))] as $a |
     if ($a | length) != 1 then error("failed to resolve Corvus release: no unique corvus-linux-" + $arch + "-flatpark.tar.gz")
     else {filename: "corvus.tar.gz", arch: $arch, url: $a[0].browser_download_url} end]} |
  if (.version | length) > 0 and (.releaseDate | length) > 0 then . else error("missing release metadata") end
' <<<"$release"
