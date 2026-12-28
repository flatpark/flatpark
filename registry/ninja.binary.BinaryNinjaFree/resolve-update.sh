#!/usr/bin/env bash
# Update resolver for Binary Ninja Free.
#
# Prints the latest stable release and its official Linux zips as JSON on
# stdout; logs go to stderr. Vector 35 publishes the free builds as GitHub
# releases in Vector35/binaryninja-api, tagged "stable/<version>" (for example
# stable/6.0.10905). releases/latest is the newest stable release. Each release
# carries binaryninja_free_linux.zip (x86_64) and, since 6.0, also
# binaryninja_free_linux-arm.zip (aarch64), next to the macOS and Windows
# builds. Both Linux assets are matched by exact name.
set -euo pipefail

repo="Vector35/binaryninja-api"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
case "$tag" in
  stable/*) version="${tag#stable/}" ;;
  *) echo "latest release is not a stable release: $tag" >&2; exit 1 ;;
esac
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || { echo "unexpected Binary Ninja tag: $tag" >&2; exit 1; }
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

asset_url() {
  jq -r --arg name "$1" '[.assets[] | select(.name == $name) | .browser_download_url]
        | if length == 1 then .[0] else empty end' <<<"$rel"
}
url_x64="$(asset_url binaryninja_free_linux.zip)"
url_arm="$(asset_url binaryninja_free_linux-arm.zip)"

[ -n "$version" ] && [ -n "$url_x64" ] && [ -n "$url_arm" ] && [ -n "$date" ] || {
  echo "failed to resolve Binary Ninja Free release $tag" >&2
  exit 1
}
for u in "$url_x64" "$url_arm"; do
  case "$u" in
    https://github.com/Vector35/binaryninja-api/releases/download/*) ;;
    *) echo "refusing a download URL outside Binary Ninja's release host: $u" >&2; exit 1 ;;
  esac
done

echo "resolved Binary Ninja Free $version ($date): $url_x64 | $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x64" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"binaryninja_free_linux.zip", arch:"x86_64", url:$u},
     {filename:"binaryninja_free_linux.zip", arch:"aarch64", url:$ua}
   ]}'
