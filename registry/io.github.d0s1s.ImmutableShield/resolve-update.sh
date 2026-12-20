#!/usr/bin/env bash
set -euo pipefail

repo="d0s1s/immutable-shield"
command -v curl >/dev/null 2>&1 || { echo "missing curl" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "missing jq" >&2; exit 1; }

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/d0s1s/immutable-shield/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "unexpected tag: $tag" >&2; exit 1; }
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Upstream's own release asset, not GitHub's tag archive (a generated archive
# isn't guaranteed byte-stable).
name="immutable-shield-${version}.tar.gz"
url="$(jq -r --arg n "$name" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
[[ "$url" == "https://github.com/$repo/releases/download/$tag/$name" ]] || {
  echo "release $tag has no asset $name" >&2; exit 1; }

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"immutable-shield.tar.gz", arch:"x86_64",  url:$u},
     {filename:"immutable-shield.tar.gz", arch:"aarch64", url:$u}
   ]}'
