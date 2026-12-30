#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/anomalyco/isocast/releases/latest)"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at | split("T")[0]' <<<"$rel")"
x64="$(jq -er '.assets[] | select(.name == "isocast-linux-x86_64.tar.gz") | .browser_download_url' <<<"$rel")"
arm64="$(jq -er '.assets[] | select(.name == "isocast-linux-aarch64.tar.gz") | .browser_download_url' <<<"$rel")"
jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm64" '{version:$v, releaseDate:$d, sources:[{filename:"isocast.tar.gz",arch:"x86_64",url:$x},{filename:"isocast.tar.gz",arch:"aarch64",url:$a}]}'
