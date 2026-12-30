#!/usr/bin/env bash
set -euo pipefail

repo="tuna-os/gtk-office-suite"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg a "$1" '[.assets[] | select(.name == ("letters-" + $a + ".tar.gz")) | .browser_download_url]
                      | if length == 1 then .[0] else empty end' <<<"$rel"
}
url_x86="$(asset x86_64)"
url_arm="$(asset aarch64)"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve letters release" >&2; exit 1; }
echo "resolved letters $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"letters.tar.gz", arch:"x86_64", url:$u},
    {filename:"letters.tar.gz", arch:"aarch64", url:$ua}
  ]}'
