#!/usr/bin/env bash
# Resolve the latest Ardia Linux nightly tarballs (x86_64 and aarch64).
#
# Upstream publishes CI engine artifacts (engine-*, windows-engine-*) alongside
# browser nightlies (vX.Y.Z-nightly.N). Pick the newest non-draft nightly tag
# that carries both Linux tarballs. FlatPark's update-pins.mjs downloads each
# archive and computes its sha256 and size.
set -euo pipefail

repo="ardia-browser/ardia"
api="https://api.github.com/repos/$repo/releases?per_page=40"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$api")"
pick="$(jq -c '
  [ .[]
    | select(.draft == false)
    | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+-nightly\\.[0-9]+$"))
    | (.tag_name | sub("^v"; "")) as $ver
    | {
        version: $ver,
        publishedAt: .published_at,
        releaseDate: (.published_at | .[0:10]),
        x64: ([.assets[] | select(.name == ("Ardia-" + $ver + "-linux-x64.tar.xz")) | .browser_download_url] | first),
        arm64: ([.assets[] | select(.name == ("Ardia-" + $ver + "-linux-arm64.tar.xz")) | .browser_download_url] | first)
      }
    | select(.x64 != null and .arm64 != null)
  ]
  | sort_by(.publishedAt)
  | last // empty
' <<<"$rels")"

[ -n "$pick" ] || { echo "no Ardia nightly release with x86_64 and arm64 Linux tarballs found" >&2; exit 1; }

version="$(jq -r '.version' <<<"$pick")"
date="$(jq -r '.releaseDate' <<<"$pick")"
x86_64="$(jq -r '.x64' <<<"$pick")"
arm64="$(jq -r '.arm64' <<<"$pick")"

echo "resolved Ardia Nightly $version ($date)" >&2
jq -n --arg v "$version" --arg d "$date" --arg x "$x86_64" --arg a "$arm64" \
    '{version:$v, releaseDate:$d, sources:[
      {filename:"ardia-x86_64.tar.xz", url:$x},
      {filename:"ardia-arm64.tar.xz", url:$a}
    ]}'
