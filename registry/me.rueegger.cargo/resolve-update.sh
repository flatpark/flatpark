#!/usr/bin/env bash
# Update resolver for Cargo.
#
# Prints the latest release and its two Linux archives as JSON on stdout:
#   { "version": "51.1", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "cargo.tar.xz", "arch": "x86_64", "url": "..." },
#                  { "filename": "cargo.tar.xz", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. Every release carries Cargo-<version>-linux-x86_64.tar.xz
# and Cargo-<version>-linux-aarch64.tar.xz; the macOS ZIP of the same release
# is ignored.
set -euo pipefail

repo="srueegger/me.rueegger.cargo"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("-linux-x86_64\\.tar\\.xz$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name | test("-linux-aarch64\\.tar\\.xz$")) | .browser_download_url' <<<"$rel" | head -n1)"

case "$version" in
  ""|null) echo "no version (tag) in the latest Cargo release" >&2; exit 1 ;;
esac
[ -n "$url" ] || { echo "no x86_64 archive in the latest Cargo release" >&2; exit 1; }
[ -n "$url_arm" ] || { echo "no aarch64 archive in the latest Cargo release" >&2; exit 1; }
echo "resolved Cargo $version ($date): $url, $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"cargo.tar.xz", arch:"x86_64", url:$u}, {filename:"cargo.tar.xz", arch:"aarch64", url:$ua}]}'
