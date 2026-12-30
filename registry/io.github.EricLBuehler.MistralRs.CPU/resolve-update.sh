#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/EricLBuehler/mistral.rs/releases/latest)"
jq -e '
  . as $r
  | [.assets[] | select(.name == "mistralrs-cpu-x86_64-unknown-linux-gnu.tar.gz")] as $x86
  | [.assets[] | select(.name == "mistralrs-cpu-aarch64-unknown-linux-gnu.tar.gz")] as $arm
  | if ($x86 | length) != 1 or ($arm | length) != 1 then error("expected exactly one x86_64 and one aarch64 Linux CPU asset") else
    {version: (.tag_name | ltrimstr("v")),
     releaseDate: $r.published_at[0:10],
     sources: [
       {filename: "mistralrs.tar.gz", arch: "x86_64", url: $x86[0].browser_download_url},
       {filename: "mistralrs.tar.gz", arch: "aarch64", url: $arm[0].browser_download_url}
     ]}
    end
' <<<"$release"
