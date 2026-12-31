#!/usr/bin/env bash
# Update resolver for OpenWork.
#
# The same GitHub release also ships cloud and enterprise builds, and an
# AppImage beside the tarballs. Take only openwork-linux-{x64,arm64}-<version>.tar.gz.
# Every stable release carries both (the repo's other tags, alpha-windows-latest
# and coworker-*, are prereleases), so this reads releases/latest and fails
# when either tarball is missing instead of settling on an older release.
# Prints JSON on stdout:
#   { "version": "0.18.62", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "openwork.tar.gz", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting.
set -euo pipefail

repo="different-ai/openwork"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"

date="$(jq -r '.published_at[0:10]' <<<"$rel")"
read -r version url_x86 url_arm < <(jq -r '
  [ .assets[] | select(.name | test("^openwork-linux-x64-[0-9.]+\\.tar\\.gz$")) ] as $x86
  | [ .assets[] | select(.name | test("^openwork-linux-arm64-[0-9.]+\\.tar\\.gz$")) ] as $arm
  | if ($x86 | length) == 1 and ($arm | length) == 1 then
      ($x86[0].name | capture("^openwork-linux-x64-(?<v>[0-9.]+)\\.tar\\.gz$").v) as $vx
      | ($arm[0].name | capture("^openwork-linux-arm64-(?<v>[0-9.]+)\\.tar\\.gz$").v) as $va
      | if $vx == $va then "\($vx) \($x86[0].browser_download_url) \($arm[0].browser_download_url)" else empty end
    else empty end
' <<<"$rel") || true

[ -n "${version:-}" ] && [ -n "${url_x86:-}" ] && [ -n "${url_arm:-}" ] || { echo "failed to resolve OpenWork release" >&2; exit 1; }
echo "resolved OpenWork $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"openwork.tar.gz", arch:"x86_64", url:$u},
    {filename:"openwork.tar.gz", arch:"aarch64", url:$ua}
  ]}'
