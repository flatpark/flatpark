#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/lobbystack/noura/releases/latest)"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at[:10]' <<<"$rel")"
url="$(jq -r --arg name "noura_${version}_amd64.deb" '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"
[[ -n "$version" && "$version" != null && -n "$date" && "$date" != null && -n "$url" && "$url" != *$'\n'* ]] || { echo 'release is missing a unique Debian asset' >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url" '{version:$v, releaseDate:$d, sources:[{filename:"noura.deb", url:$u}]}'
