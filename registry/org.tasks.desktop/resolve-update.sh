#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/tasks/tasks/releases/latest)"
version="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at[:10]' <<<"$rel")"
x64="$(jq -er --arg n "tasks-org-${version}-linux-amd64.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
arm="$(jq -er --arg n "tasks-org-${version}-linux-aarch64.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm" '{version:$v,releaseDate:$d,sources:[{filename:"tasks.tar.gz",arch:"x86_64",url:$x},{filename:"tasks.tar.gz",arch:"aarch64",url:$a}]}'
