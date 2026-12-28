#!/usr/bin/env bash
# Update resolver for Open Suite: prints the latest release and its Linux
# x86_64 AppImage as JSON on stdout. Logs go to stderr.
set -euo pipefail

repo="open-web-security/open-suite"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Releases are timestamp tags such as 20261227-200245; the Linux x86_64 build
# is opensuite-linux-x64.appimage.
[[ "$version" =~ ^[0-9]{8}-[0-9]{6}$ ]] || { echo "unexpected Open Suite release tag: $version" >&2; exit 1; }
url="$(jq -r '.assets[] | select(.name == "opensuite-linux-x64.appimage") | .browser_download_url' <<<"$rel")"
sha="$(jq -r '.assets[] | select(.name == "opensuite-linux-x64.appimage") | .digest // ""' <<<"$rel" | sed 's/^sha256://')"
size="$(jq -r '.assets[] | select(.name == "opensuite-linux-x64.appimage") | .size' <<<"$rel")"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url" ] || { echo "failed to resolve Open Suite release" >&2; exit 1; }
echo "resolved Open Suite $version ($date): $url" >&2

if [[ "$sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$size" =~ ^[0-9]+$ ]]; then
    jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg s "$sha" --argjson n "$size" \
      '{version:$v, releaseDate:$d, releaseUrl:("https://github.com/open-web-security/open-suite/releases/tag/" + $v), sources:[{filename:"opensuite.appimage", url:$u, sha256:$s, size:$n}]}'
else
    jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
      '{version:$v, releaseDate:$d, releaseUrl:("https://github.com/open-web-security/open-suite/releases/tag/" + $v), sources:[{filename:"opensuite.appimage", url:$u}]}'
fi
