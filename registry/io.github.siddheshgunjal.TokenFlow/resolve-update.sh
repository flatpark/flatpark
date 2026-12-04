#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/siddheshgunjal/TokenFlow/releases/latest)"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at[:10]' <<<"$rel")"
url="$(jq -r --arg name "TokenFlow-${version}-linux-x86_64.deb" '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"
arm="$(jq -r --arg name "TokenFlow-${version}-linux-aarch64.deb" '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"
[ -n "$version" ] && [ -n "$url" ] && [ -n "$arm" ] || { echo 'TokenFlow release asset missing' >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg a "$arm" '{version:$v,releaseDate:$d,sources:[{filename:"tokenflow.deb",arch:"x86_64",url:$u},{filename:"tokenflow.deb",arch:"aarch64",url:$a}]}'
