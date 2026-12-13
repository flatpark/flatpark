#!/usr/bin/env bash
# Update resolver for DBDelve.
#
# Prints the latest version, release date and the official Linux tarballs (one
# per arch) as JSON on stdout; logs go to stderr. Hashing and manifest
# rewriting are handled by FlatPark's update automation.
#
# Each release names its tarball after its own version and arch
# (dbdelve-<version>-linux-<arch>.tar.gz), so the exact name is matched and an
# upstream rename fails loudly instead of pinning nothing. releases/latest
# skips the nightly prereleases.
set -euo pipefail

repo="ShayanAbbas1/dbdelve"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg v "$version" '[.assets[] | select(.name == "dbdelve-" + $v + "-linux-x86_64.tar.gz") | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"
url_arm="$(jq -r --arg v "$version" '[.assets[] | select(.name == "dbdelve-" + $v + "-linux-aarch64.tar.gz") | .browser_download_url]
              | if length == 1 then .[0] else empty end' <<<"$rel")"
[ -n "$url_arm" ] || { echo "no aarch64 build in this release" >&2; exit 1; }

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve DBDelve release" >&2
  exit 1
}
echo "resolved DBDelve $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"dbdelve.tar.gz", arch:"x86_64", url:$u}, {filename:"dbdelve.tar.gz", arch:"aarch64", url:$ua}]}'
