#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/sorinirimies/gitkraft/releases/latest)"
jq -e '{version: (.tag_name | sub("^v"; "")), releaseDate: .published_at[:10], sources: [.assets[] | select(.name == "gitkraft-x86_64-unknown-linux-gnu.tar.gz" or .name == "gitkraft-aarch64-unknown-linux-gnu.tar.gz") | {filename:"gitkraft.tar.gz", url:.browser_download_url, arch:(if .name | contains("x86_64") then "x86_64" else "aarch64" end)}]} | select(.sources | length == 2)' <<<"$rel"
