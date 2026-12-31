#!/usr/bin/env bash
# Update resolver for Serein.
#
# Prints the newest release and its Ubuntu amd64 and arm64 .debs as JSON on stdout:
#   { "version": "1.0.0-nightly.20261126.105", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "serein.deb", "arch": "x86_64", "url": "..." },
#                  { "filename": "serein.deb", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting.
#
# Every Serein release so far is a nightly flagged as a pre-release, so
# `releases/latest` (which skips pre-releases) answers 404. Take the newest
# published release, nightly or stable, by published_at. The pick must carry the
# .deb: a release without it fails the run instead of settling on an older one.
set -euo pipefail

repo="ViceVerse-cz/Serein"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30" |
       jq -c '[.[] | select(.draft | not)] | sort_by(.published_at) | last')"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Ubuntu 26.04 amd64 and arm64 packages; the same release also carries
# Fedora/openSUSE .rpm files, an Arch package and an AppImage.
url_x86="$(jq -r '.assets[] | select(.name | test("-Linux-ubuntu-26\\.04-serein_[^/]*_amd64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name | test("-Linux-ubuntu-26\\.04-serein_[^/]*_arm64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve serein release" >&2; exit 1; }
echo "resolved serein $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"serein.deb", arch:"x86_64", url:$u},
    {filename:"serein.deb", arch:"aarch64", url:$ua}
  ]}'
