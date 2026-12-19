#!/usr/bin/env bash
set -euo pipefail
# Tags are v1.13.0-reto, and from 1.14.0 v1.14.0-reto-release.
headers=()
if [ -n "${GITHUB_TOKEN:-}" ]; then headers=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
releases=$(curl -fsSL "${headers[@]}" 'https://api.github.com/repos/retoaccess1/haveno-reto/releases?per_page=100')
release=$(jq -c '[.[] | select(.draft == false and .prerelease == false) | select(.tag_name | test("^v?[0-9]+\\.[0-9]+\\.[0-9]+-reto(-release)?$")) | (.tag_name | ltrimstr("v") | sub("-reto(-release)?$"; "")) as $v | select(any(.assets[]; .name == ("haveno-v" + $v + "-linux-x86_64-installer.deb")))] | sort_by(.published_at) | last // empty' <<<"$releases")
[ -n "$release" ] || { echo 'no official RetoSwap Linux release found' >&2; exit 1; }
asset=$(jq -c '[.assets[] | select(.name | test("^haveno-v[0-9]+\\.[0-9]+\\.[0-9]+-linux-x86_64-installer\\.deb$"))] | if length == 1 then .[0] else empty end' <<<"$release")
[ -n "$asset" ] || { echo 'ambiguous installer' >&2; exit 1; }
jq -n --arg version "$(jq -r '.tag_name | ltrimstr("v") | sub("-reto(-release)?$"; "")' <<<"$release")" --arg date "$(jq -r '.published_at[0:10]' <<<"$release")" --arg url "$(jq -r '.browser_download_url' <<<"$asset")" --arg releaseUrl "$(jq -r '.html_url' <<<"$release")" '{version:$version,releaseDate:$date,releaseUrl:$releaseUrl,sources:[{filename:"haveno.deb",url:$url}]}'
