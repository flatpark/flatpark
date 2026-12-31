#!/usr/bin/env bash
# The latest Lovelycat release and its Linux x86_64 and arm64 archives, as JSON on stdout.
# Releases are tagged v<version>; the Linux archives have fixed names.
set -euo pipefail

repo="LovelyTeams/Lovelycat"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url_x86="$(jq -r '.assets[] | select(.name == "lovelycat-linux-x86_64.tar.gz") | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name == "lovelycat-linux-arm64.tar.gz") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve the Lovelycat release" >&2; exit 1; }
echo "resolved Lovelycat $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"lovelycat.tar.gz", arch:"x86_64", url:$u},
    {filename:"lovelycat.tar.gz", arch:"aarch64", url:$ua}
  ]}'
