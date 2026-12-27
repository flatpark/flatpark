#!/usr/bin/env bash
# AntSword's official Linux builds are published on the AntSword-Loader repo's
# GitHub releases (the main antSword repo holds the source the loader downloads
# at run time, not a Linux binary). releases/latest is the newest non-prerelease;
# each one ships AntSword-Loader-v<ver>-linux-x64.zip and -linux-arm64.zip. The
# ia32 and armv7l assets are intentionally skipped: FlatPark builds only x86_64
# and aarch64.
set -euo pipefail

repo="AntSwordProject/AntSword-Loader"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url_x64="$(jq -r '.assets[] | select(.name | test("-linux-x64\\.zip$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm64="$(jq -r '.assets[] | select(.name | test("-linux-arm64\\.zip$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url_x64" ] && [ -n "$url_arm64" ] \
    || { echo "failed to resolve AntSword-Loader release" >&2; exit 1; }

jq -n --arg v "$version" --arg d "$date" --arg x "$url_x64" --arg a "$url_arm64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"antsword.zip", arch:"x86_64", url:$x},
     {filename:"antsword.zip", arch:"aarch64", url:$a}
   ]}'
