#!/usr/bin/env bash
# Track the official Unsloth desktop release for Linux.
set -euo pipefail
repo="unslothai/unsloth"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
url_x86="$(jq -r '.assets[] | select(.name == "Unsloth-Desktop-Ubuntu.deb") | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name == "Unsloth-Desktop-Ubuntu-ARM64.deb") | .browser_download_url' <<<"$rel" | head -n1)"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve release" >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"app.deb", arch:"x86_64", url:$u},
    {filename:"app.deb", arch:"aarch64", url:$ua}
  ]}'
