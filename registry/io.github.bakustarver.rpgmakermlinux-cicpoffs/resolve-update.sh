#!/usr/bin/env bash
# Update resolver for RPG Maker for Linux (rpgmakermlinux-cicpoffs).
#
# Prints the latest launcher release and its x86_64 and aarch64 tarballs as
# JSON on stdout. Logs go to stderr.
set -euo pipefail

repo="bakustarver/rpgmakermlinux-cicpoffs"

# releases/latest is not used: the newest release, appimagev1 (published
# 2026-06-28), ships only the separate mkxp-z AppImage bundles, not the
# launcher tarballs. Walk the list and take the newest release whose tag is
# v<version> and that carries the x86_64 launcher tarball.
releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30")"

rel="$(jq -c '[.[] | select(.draft | not) | select(.prerelease | not)
              | select(.tag_name | test("^v[0-9]+\\.[0-9]+"))
              | select(any(.assets[]; .name | test("^rpgmakerlinux-x86_64-v[0-9.]+\\.tar\\.gz$")))]
             | sort_by(.published_at) | last' <<<"$releases")"
[ -n "$rel" ] && [ "$rel" != "null" ] || { echo "no launcher release found" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "rpgmakerlinux-x86_64-v${version}.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
url_arm="$(jq -r --arg n "rpgmakerlinux-aarch64-v${version}.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
[ -n "$url" ] && [ -n "$url_arm" ] || { echo "missing launcher tarball for $version" >&2; exit 1; }
echo "resolved RPG Maker for Linux $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"rpgmakerlinux.tar.gz", arch:"x86_64", url:$u},
     {filename:"rpgmakerlinux.tar.gz", arch:"aarch64", url:$ua}]}'
