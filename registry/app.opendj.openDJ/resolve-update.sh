#!/usr/bin/env bash
set -euo pipefail
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/openwave-studio/opendj/releases/latest)"
version="$(jq -er '.tag_name | ltrimstr("v") | select(length > 0)' <<<"$rel")"
date="$(jq -er '.published_at | .[0:10]' <<<"$rel")"
x86="$(jq -er --arg n "opendj-${version}-linux-x86_64.tar.gz" '.assets | map(select(.name == $n)) | if length == 1 then .[0].browser_download_url else error("expected one x86_64 tarball") end' <<<"$rel")"
arm="$(jq -er --arg n "opendj-${version}-linux-aarch64.tar.gz" '.assets | map(select(.name == $n)) | if length == 1 then .[0].browser_download_url else error("expected one aarch64 tarball") end' <<<"$rel")"
jq -n --arg v "$version" --arg d "$date" --arg x "$x86" --arg a "$arm" '{version:$v, releaseDate:$d, sources:[{filename:"opendj.tar.gz", arch:"x86_64", url:$x}, {filename:"opendj.tar.gz", arch:"aarch64", url:$a}]}'
