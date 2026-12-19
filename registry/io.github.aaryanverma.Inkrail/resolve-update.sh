#!/usr/bin/env bash
# Update resolver for Inkrail.
#
# Prints the latest version, release date and the official Linux portable
# archives (x64 and arm64) as JSON on stdout; logs go to stderr. Hashing and
# manifest rewriting are handled by FlatPark's update automation.
#
# Each release also carries .deb/.rpm builds and Windows/macOS zips; the
# archives are matched on their exact Inkrail-Linux-<arch>.tar.gz names, and an
# ambiguous or missing match is an error.
set -euo pipefail

repo="Aaryanverma/inkrail"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
pick() {
  jq -r --arg n "$1" '[.assets[] | select(.name == $n) | .browser_download_url]
                      | if length == 1 then .[0] else empty end' <<<"$rel"
}
url="$(pick Inkrail-Linux-x64.tar.gz)"
url_arm="$(pick Inkrail-Linux-arm64.tar.gz)"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve Inkrail release" >&2
  exit 1
}
echo "resolved Inkrail $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"inkrail.tar.gz", arch:"x86_64", url:$u}, {filename:"inkrail.tar.gz", arch:"aarch64", url:$ua}]}'
