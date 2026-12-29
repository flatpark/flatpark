#!/usr/bin/env bash
# Update resolver for greycard.
#
# The same GitHub release also ships AppImages, plus macOS and
# Windows archives. Take the official x86_64 and aarch64 Linux tar.gz.
# Among the releases that have both, pick the highest version number,
# not the newest publish date.
# Prints JSON on stdout:
#   { "version": "0.15.0", "releaseDate": "YYYY-MM-DD", "releaseUrl": "...",
#     "sources": [ { "filename": "greycard.tar.gz", "arch": "x86_64", "url": "..." },
#                  { "filename": "greycard.tar.gz", "arch": "aarch64", "url": "..." } ] }
set -euo pipefail

repo="jessolmstead/greycard"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

best="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=30" | jq '
  def asset($a): [ .assets[] | select(.name | test("^greycard-[0-9][0-9.]*-" + $a + "-linux\\.tar\\.gz$"))
                             | .browser_download_url ][0];
  [ .[] | select((.draft or .prerelease) | not)
        | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))
        | { published: .published_at,
            html: .html_url,
            ver: (.tag_name | ltrimstr("v")),
            x64: asset("x86_64"),
            arm: asset("aarch64") }
        | select(.x64 and .arm) ]
  | max_by(.ver | split(".") | map(tonumber))')"

version="$(jq -r '.ver // empty' <<<"$best")"
date="$(jq -r '.published // empty' <<<"$best" | cut -c1-10)"
release_url="$(jq -r '.html // empty' <<<"$best")"
x64="$(jq -r '.x64 // empty' <<<"$best")"
arm="$(jq -r '.arm // empty' <<<"$best")"

[ -n "$version" ] && [ -n "$x64" ] && [ -n "$arm" ] || { echo "failed to resolve greycard release" >&2; exit 1; }
echo "resolved greycard $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg r "$release_url" --arg x "$x64" --arg a "$arm" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[
     {filename:"greycard.tar.gz", arch:"x86_64", url:$x},
     {filename:"greycard.tar.gz", arch:"aarch64", url:$a}]}'
