#!/usr/bin/env bash
set -euo pipefail

# The repository releases several products, so releases/latest is the office
# suite's, never Mandelbrot's. Walk the list and take the most recently published
# mandelbrot-v* release that is not a draft or prerelease and has both tarballs.
# The suite releases often, so walk every page.
repo="tuna-os/gtk-office-suite"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

found='[]'
page=1
while :; do
  batch="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
            "https://api.github.com/repos/$repo/releases?per_page=100&page=$page")"
  [ "$(jq 'length' <<<"$batch")" -gt 0 ] || break
  found="$(jq -c --argjson found "$found" '
    def has($n): any(.assets[]; .name == $n);
    $found + [.[]
      | select((.draft or .prerelease) | not)
      | select(.tag_name | startswith("mandelbrot-v"))
      | select(has("mandelbrot-x86_64.tar.gz") and has("mandelbrot-aarch64.tar.gz"))
      | {tag_name, published_at, assets: [.assets[] | {name, browser_download_url}]}]' <<<"$batch")"
  page=$((page + 1))
done

rel="$(jq -c 'max_by(.published_at) // empty' <<<"$found")"
[ -n "$rel" ] || { echo "no mandelbrot release found" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("mandelbrot-v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() { jq -r --arg n "mandelbrot-$1.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel"; }
url_x86="$(asset x86_64)"
url_arm="$(asset aarch64)"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve mandelbrot release" >&2; exit 1; }
echo "resolved mandelbrot $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"mandelbrot.tar.gz", arch:"x86_64", url:$u},
    {filename:"mandelbrot.tar.gz", arch:"aarch64", url:$ua}
  ]}'
