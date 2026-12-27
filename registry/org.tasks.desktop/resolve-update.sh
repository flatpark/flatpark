#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/tasks/tasks/releases/latest)"
version="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at[:10]' <<<"$rel")"
# The tarball carries its own three-part version: tag 15.15 ships
# tasks-org-15.15.0-linux-amd64.tar.gz, so match the pattern, not the tag.
asset() {
    jq -er --arg re "^tasks-org-[0-9][0-9.]*-linux-$1\\.tar\\.gz$" \
        '[.assets[] | select(.name | test($re)) | .browser_download_url] | if length == 1 then .[0] else error("") end' <<<"$rel" 2>/dev/null \
        || { echo "expected one tasks-org-*-linux-$1.tar.gz in release $version" >&2; exit 1; }
}
x64="$(asset amd64)"
arm="$(asset aarch64)"
jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm" '{version:$v,releaseDate:$d,sources:[{filename:"tasks.tar.gz",arch:"x86_64",url:$x},{filename:"tasks.tar.gz",arch:"aarch64",url:$a}]}'
