#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/VocaHQ/vocalinux/releases/latest)"

jq -e '
  . as $release
  | (.tag_name | capture("^v(?<version>[0-9]+\\.[0-9]+\\.[0-9]+)$").version) as $version
  | {
      version: $version,
      releaseDate: ($release.published_at | split("T")[0]),
      releaseUrl: $release.html_url,
      sources: [
        ("x86_64", "aarch64") as $arch
        | ("Vocalinux-" + $version + "-" + $arch + ".AppImage") as $name
        | ([$release.assets[] | select(.name == $name) | .browser_download_url]
           | if length == 1 and (.[0] | type == "string" and length > 0) then .[0]
             else error("Expected one download URL for " + $name) end) as $url
        | {filename: "Vocalinux.AppImage", url: $url, arch: $arch}
      ]
    }
' <<<"$release"
