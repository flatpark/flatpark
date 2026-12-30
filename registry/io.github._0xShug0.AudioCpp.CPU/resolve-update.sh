#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/0xShug0/audio.cpp/releases/latest)"
jq -e '
  . as $r |
  [.assets[] | select(.name == ("audio-" + $r.tag_name + "-bin-ubuntu-x64-cpu-portable.tar.gz"))] as $x86 |
  [.assets[] | select(.name == ("audio-" + $r.tag_name + "-bin-ubuntu-arm64-cpu-portable.tar.gz"))] as $arm |
  if ($x86 | length) != 1 or ($arm | length) != 1 then error("expected one x64 and one arm64 cpu portable Linux asset") else
    {version: (.tag_name | ltrimstr("v")), releaseDate: .published_at[0:10],
      sources: [
        {filename: "audio.tar.gz", arch: "x86_64", url: $x86[0].browser_download_url},
        {filename: "audio.tar.gz", arch: "aarch64", url: $arm[0].browser_download_url}
      ]}
    end' <<<"$release"
