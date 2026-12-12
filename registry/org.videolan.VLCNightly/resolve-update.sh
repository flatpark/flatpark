#!/usr/bin/env bash
# Update resolver for VLC Nightly.
#
# jing2uo/vlc-nightly-release tags each build <series>-<YYYYMMDD>[.N] (4.0-20261212)
# and names its assets vlc-nightly-<series>-<arch>.tar.zst; the series follows
# VLC master's configure.ac, so 5.0 builds need no change here. A build is
# published, as the latest (non-pre)release, only after both arches passed.
set -euo pipefail

repo="jing2uo/vlc-nightly-release"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
notes_url="$(jq -r '.html_url' <<<"$rel")"
series="${version%-*}"

asset_url() {
  jq -r --arg name "vlc-nightly-$series-$1.tar.zst" \
    '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel"
}
url_x86_64="$(asset_url x86_64)"
url_aarch64="$(asset_url aarch64)"

[[ $version =~ ^[0-9]+\.[0-9]+-[0-9]{8}(\.[0-9]+)?$ ]] && [ -n "$url_x86_64" ] && [ -n "$url_aarch64" ] || {
  echo "failed to resolve VLC Nightly release ($version)" >&2
  exit 1
}
echo "resolved VLC Nightly $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg n "$notes_url" \
      --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  '{version:$v, releaseDate:$d, releaseUrl:$n, sources:[
     {filename:"vlc.tar.zst", arch:"x86_64",  url:$ux},
     {filename:"vlc.tar.zst", arch:"aarch64", url:$ua}
   ]}'
