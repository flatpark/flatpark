#!/usr/bin/env bash
# Update resolver for Prism: the latest GitHub release and its portable x86_64
# and arm64 Linux tarballs. Prints JSON on stdout, logs to stderr.
set -euo pipefail

repo="Boof2015/prism"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The portable x86_64 tarball. Since v0.5.0 it is
# `prism-<version>-linux-x64.tar.gz` and the version in the asset keeps the
# `-beta` the tag dropped (tag v0.5.0, asset prism-0.5.0-beta-linux-x64.tar.gz),
# so the version comes from the asset name. Up to v0.4.0-beta it was
# `prism-<version>.tar.gz` with the tag's version. The arm64 tarball is
# `prism-<version>-linux-arm64.tar.gz`; the version is read from the x64 name.
# The .deb, .rpm, AppImage and macOS/Windows assets never match.
asset="$(jq -r --arg old "prism-${tag#v}.tar.gz" \
        '[.assets[] | select((.name | test("^prism-.+-linux-x64\\.tar\\.gz$")) or .name == $old)]
         | if length == 1 then .[0].name + " " + .[0].browser_download_url else empty end' <<<"$rel")"
asset_arm="$(jq -r \
        '[.assets[] | select(.name | test("^prism-.+-linux-arm64\\.tar\\.gz$"))]
         | if length == 1 then .[0].name + " " + .[0].browser_download_url else empty end' <<<"$rel")"
name="${asset%% *}"
url_x86="${asset#* }"
url_arm="${asset_arm#* }"
version="${name#prism-}"
version="${version%-linux-x64.tar.gz}"
version="${version%.tar.gz}"

[ -n "$asset" ] && [ -n "$asset_arm" ] && [ -n "$version" ] || { echo "failed to resolve Prism release" >&2; exit 1; }
echo "resolved Prism $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"prism.tar.gz", arch:"x86_64", url:$u},
    {filename:"prism.tar.gz", arch:"aarch64", url:$ua}
  ]}'
