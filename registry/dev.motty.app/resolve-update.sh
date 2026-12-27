#!/usr/bin/env bash
# Update resolver for Motty: the latest GitHub release and its portable Linux
# tarballs (amd64, arm64). JSON on stdout, logs on stderr.
set -euo pipefail

repo="t8y2/motty"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg a "$1" '.assets[] | select(.name | test("^motty-[0-9][0-9.]*-linux-" + $a + "\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1
}
x64="$(asset amd64)"
arm="$(asset arm64)"

[ -n "$version" ] && [ -n "$x64" ] && [ -n "$arm" ] || { echo "failed to resolve motty release" >&2; exit 1; }
echo "resolved motty $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg x "$x64" --arg a "$arm" \
  '{version:$v, releaseDate:$d, releaseUrl:("https://github.com/t8y2/motty/releases/tag/v"+$v), sources:[
     {filename:"motty.tar.gz", arch:"x86_64", url:$x},
     {filename:"motty.tar.gz", arch:"aarch64", url:$a}]}'
