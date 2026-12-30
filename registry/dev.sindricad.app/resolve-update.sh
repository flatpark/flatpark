#!/usr/bin/env bash
# Update resolver for SindriCAD.
#
# Prints the newest build, its date and its Linux x86_64 AppImage as JSON on
# stdout; logs go to stderr. Hashing and manifest rewriting are handled by
# FlatPark's update automation.
#
# Upstream rebuilds every green commit into the rolling `beta` prerelease and
# replaces its files each time, so a URL under that tag stops working at the
# next build. Each build is also published as a prerelease under its own tag
# (v0.1.<N>, the last ten kept), whose URL stays. Among the releases carrying
# the newest build that one is preferred, and `beta` is the fallback. Builds
# are ordered by the version in the asset name
# (SindriCAD_<version>_amd64.AppImage), never by tag or date.
set -euo pipefail

repo="MakerViking/sindricad"
auth=(${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"})

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

releases="$(curl -fsSL "${auth[@]}" \
  "https://api.github.com/repos/$repo/releases?per_page=30")"

# One candidate per release with exactly one x86_64 AppImage.
pick="$(jq -c '
  [ .[] | select(.draft == false)
    | .tag_name as $tag
    | [.assets[] | select(.name | test("^SindriCAD_[0-9]+(\\.[0-9]+)*_amd64\\.AppImage$"))] as $imgs
    | select($imgs | length == 1)
    | $imgs[0] as $img
    | {
        tag: $tag,
        version: ($img.name | capture("^SindriCAD_(?<v>[0-9.]+)_amd64").v),
        date: ($img.updated_at | .[0:10]),
        url: $img.browser_download_url
      }
  ]
  | sort_by((.version | split(".") | map(tonumber)), (if .tag == "beta" then 0 else 1 end))
  | last // empty
' <<<"$releases")"

[ -n "$pick" ] || { echo "no release with a SindriCAD x86_64 AppImage found" >&2; exit 1; }

version="$(jq -r .version <<<"$pick")"
date="$(jq -r .date <<<"$pick")"
url="$(jq -r .url <<<"$pick")"
echo "resolved SindriCAD $version ($date) from tag $(jq -r .tag <<<"$pick")" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"sindricad.AppImage", url:$u}]}'
