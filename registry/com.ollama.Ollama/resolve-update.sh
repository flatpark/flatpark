#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/ollama/ollama/releases/latest)"
jq -e '
  [.assets[] | select(.name == "ollama-linux-amd64.tar.zst")] as $x86
  | [.assets[] | select(.name == "ollama-linux-arm64.tar.zst")] as $arm
  | if ($x86 | length) != 1 or ($arm | length) != 1 then error("expected exactly one Linux amd64 and one arm64 asset") else
    {version: (.tag_name | ltrimstr("v")), releaseDate: .published_at[0:10],
     sources: [
       {filename: "ollama.tar.zst", arch: "x86_64", url: $x86[0].browser_download_url},
       {filename: "ollama.tar.zst", arch: "aarch64", url: $arm[0].browser_download_url}
     ]}
    end' <<<"$release"
