#!/usr/bin/env bash
# Update resolver for JHenTai.
#
# Prints the latest release and its two Linux .deb assets as JSON on stdout.
# Logs go to stderr. No hashing; update-pins reads digest and size from the
# releases API. Tags are "v8.0.18"; assets are
# JHenTai-<version>+<build>-Linux-x64.deb and -Linux-arm64.deb.
set -euo pipefail

repo="jiangtian616/JHenTai"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg re "$1" '[.assets[] | select(.name | test($re))] |
    if length == 1 then .[0].browser_download_url else empty end' <<<"$rel"
}
x64="$(asset '^JHenTai-[0-9][^/]*-Linux-x64\.deb$')"
arm="$(asset '^JHenTai-[0-9][^/]*-Linux-arm64\.deb$')"

[ -n "$version" ] && [ -n "$x64" ] && [ -n "$arm" ] || { echo "failed to resolve JHenTai release" >&2; exit 1; }
echo "resolved JHenTai $version ($date): $x64 $arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"jhentai.deb", arch:"x86_64", url:$x},
     {filename:"jhentai.deb", arch:"aarch64", url:$a}]}'
