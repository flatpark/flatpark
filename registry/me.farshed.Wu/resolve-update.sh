#!/usr/bin/env bash
# Update resolver for Wu.
#
# Prints the latest stable release and the official Linux tarballs as JSON:
#   { "version": "1.9.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "wu.tar.gz", "arch": "x86_64", "url": "..." },
#                  { "filename": "wu.tar.gz", "arch": "aarch64", "url": "..." } ] }
# GitHub publishes a sha256 digest and size for each asset, which the pin
# updater reads itself. Logs go to stderr.
set -euo pipefail

repo="dstrml/wu"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

[ "$(jq -r '.prerelease or .draft' <<<"$rel")" = "false" ] || { echo "latest release is a prerelease or draft" >&2; exit 1; }

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "unexpected tag: $tag" >&2; exit 1; }
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

asset_url() {
  jq -r --arg n "$1" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel" | head -n1
}
url_x86="$(asset_url wu-linux-x86_64.tar.gz)"
url_arm="$(asset_url wu-linux-aarch64.tar.gz)"

for pair in "x86_64:$url_x86" "aarch64:$url_arm"; do
  arch="${pair%%:*}"; url="${pair#*:}"
  [ -n "$url" ] || { echo "no Linux $arch tarball in $tag" >&2; exit 1; }
  [ "$url" = "https://github.com/$repo/releases/download/$tag/wu-linux-$arch.tar.gz" ] || {
    echo "unexpected $arch URL: $url" >&2; exit 1; }
done

echo "resolved Wu $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"wu.tar.gz", arch:"x86_64",  url:$u},
     {filename:"wu.tar.gz", arch:"aarch64", url:$ua}
   ]}'
