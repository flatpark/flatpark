#!/usr/bin/env bash
# Update resolver for PicGo.
#
# Prints the latest version, release date and the official Linux .deb for each
# arch as JSON on stdout; logs go to stderr. Hashing and manifest rewriting are
# done by FlatPark's update automation.
#
# Each release carries PicGo-<version>-amd64.deb and PicGo-<version>-arm64.deb
# next to the AppImages, a snap and the macOS/Windows installers. The .debs are
# matched on their arch and suffix, and anything but exactly one match is an
# error rather than a silent first pick.
set -euo pipefail

repo="Molunerfinn/PicGo"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
pick() {
  jq -r --arg re "$1" '[.assets[] | select(.name | test($re)) | .browser_download_url]
                       | if length == 1 then .[0] else empty end' <<<"$rel"
}
url_x64="$(pick '^PicGo-[^/]*-amd64\.deb$')"
url_arm="$(pick '^PicGo-[^/]*-arm64\.deb$')"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url_x64" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve the PicGo release" >&2
  exit 1
}
echo "resolved PicGo $version ($date): $url_x64 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x64" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"picgo.deb", arch:"x86_64", url:$u},
     {filename:"picgo.deb", arch:"aarch64", url:$ua}]}'
