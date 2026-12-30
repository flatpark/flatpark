#!/usr/bin/env bash
# Update resolver for audio.cpp (CUDA 12.8).
#
# Picks the newest published release that ships both the CUDA 12.8 Linux server
# and its matching CUDA runtime. Upstream does not build that pair for every
# release (v0.9.10-preview has a CUDA 13.0 server only), so the latest release
# alone is not enough: this package stays on the last release with the pair
# until a newer one has it again.
set -euo pipefail
releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/0xShug0/audio.cpp/releases?per_page=30")"
jq -e '
  [ .[] | select(.draft | not) | select(.prerelease | not)
    | . as $r
    | [.assets[] | select(.name == ("audio-" + $r.tag_name + "-bin-ubuntu-x64-cuda12.8-colab.tar.gz"))] as $app
    | [.assets[] | select(.name == ("audio-" + $r.tag_name + "-cudart-ubuntu-x64-cuda12.8.tar.gz"))] as $cuda
    | select(($app | length) == 1 and ($cuda | length) == 1)
    | {version: (.tag_name | ltrimstr("v")), releaseDate: .published_at[0:10],
       sources: [{filename: "audio.tar.gz", arch: "x86_64", url: $app[0].browser_download_url},
                 {filename: "cudart.tar.gz", arch: "x86_64", url: $cuda[0].browser_download_url}]}
  ] | if length == 0 then error("no recent release has a CUDA 12.8 Linux server and its matching runtime") else .[0] end' <<<"$releases"
