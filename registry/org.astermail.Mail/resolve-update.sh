#!/usr/bin/env bash
# Resolve the newest published Aster Mail release and its exact Linux .debs.
# FlatPark computes and rewrites the managed SHA-256 and size pins.
set -euo pipefail

repo=Aster-Privacy/Aster-Mail
need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

# Upstream publishes per-arch .debs under stable, version-independent names
# (Aster-Mail-amd64.deb, Aster-Mail-arm64.deb) on every release. Take the latest
# non-draft, non-prerelease release that carries both.
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq -ec '
    [.[] | select((.draft | not) and (.prerelease | not))
         | select(any(.assets[]; .name == "Aster-Mail-amd64.deb")
              and any(.assets[]; .name == "Aster-Mail-arm64.deb"))]
    | sort_by(.published_at) | last // error("no release with both Linux .debs")')"
tag="$(jq -er '.tag_name' <<<"$release")"
version="${tag#v}"
date="$(jq -er '.published_at | split("T")[0]' <<<"$release")"

asset_x64=Aster-Mail-amd64.deb
url_x64="$(jq -er --arg n "$asset_x64" \
  '[.assets[] | select(.name == $n)] | if length == 1 then .[0].browser_download_url else error("expected one amd64 .deb") end' <<<"$release")"
[[ "$url_x64" == "https://github.com/$repo/releases/download/$tag/$asset_x64" ]] || { echo "unexpected amd64 URL: $url_x64" >&2; exit 1; }

asset_arm=Aster-Mail-arm64.deb
url_arm="$(jq -er --arg n "$asset_arm" \
  '[.assets[] | select(.name == $n)] | if length == 1 then .[0].browser_download_url else error("expected one arm64 .deb") end' <<<"$release")"
[[ "$url_arm" == "https://github.com/$repo/releases/download/$tag/$asset_arm" ]] || { echo "unexpected arm64 URL: $url_arm" >&2; exit 1; }

echo "resolved Aster Mail $version ($date)" >&2
jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x64" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"aster-mail.deb", arch:"x86_64", url:$ux}, {filename:"aster-mail.deb", arch:"aarch64", url:$ua}]}'
