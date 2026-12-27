#!/usr/bin/env bash
set -euo pipefail
rel=$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/monochrome-music/desktop-app/releases/latest)
version=$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")
date=$(jq -r '.published_at | .[0:10]' <<<"$rel")
amd=$(jq -r '[.assets[] | select(.name | test("_amd64\\.deb$")) | .browser_download_url] | if length == 1 then .[0] else empty end' <<<"$rel")
arm=$(jq -r '[.assets[] | select(.name | test("_arm64\\.deb$")) | .browser_download_url] | if length == 1 then .[0] else empty end' <<<"$rel")
[ -n "$version" ] && [ -n "$date" ] && [ -n "$amd" ] && [ -n "$arm" ] || { echo "missing release asset" >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg a "$amd" --arg b "$arm" '{version:$v, releaseDate:$d, sources:[{filename:"app.deb",arch:"x86_64",url:$a},{filename:"app.deb",arch:"aarch64",url:$b}]}'
