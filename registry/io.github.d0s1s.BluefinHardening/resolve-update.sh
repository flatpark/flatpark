#!/usr/bin/env bash
set -euo pipefail

repo="d0s1s/bluefin-hardening"
command -v curl >/dev/null 2>&1 || { echo "missing curl" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "missing jq" >&2; exit 1; }

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/d0s1s/bluefin-hardening/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "unexpected tag: $tag" >&2; exit 1; }
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="https://github.com/d0s1s/bluefin-hardening/archive/refs/tags/${tag}.tar.gz"

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"bluefin-hardening.tar.gz", arch:"x86_64",  url:$u},
     {filename:"bluefin-hardening.tar.gz", arch:"aarch64", url:$u}
   ]}'
