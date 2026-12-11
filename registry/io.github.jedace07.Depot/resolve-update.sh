#!/usr/bin/env bash
set -euo pipefail
# Depot attaches depot-linux-<arch>-flatpark.tar.gz to every release.
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/jedace07/depot/releases/latest)"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$release")"
date="$(jq -r '.published_at' <<<"$release" | cut -c1-10)"
asset() { jq -r --arg n "depot-linux-$1-flatpark.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$release"; }
x86_64="$(asset x86_64)"
aarch64="$(asset aarch64)"
[ -n "$version" ] && [ -n "$x86_64" ] && [ -n "$aarch64" ] || { echo "failed to resolve Depot release" >&2; exit 1; }
jq -n --arg version "$version" --arg releaseDate "$date" --arg x86_64 "$x86_64" --arg aarch64 "$aarch64" \
  '{version:$version, releaseDate:$releaseDate, releaseUrl:("https://github.com/jedace07/depot/releases/tag/v"+$version),
    sources:[{filename:"depot.tar.gz", arch:"x86_64", url:$x86_64}, {filename:"depot.tar.gz", arch:"aarch64", url:$aarch64}]}'
