#!/usr/bin/env bash
# Update resolver: the latest GitHub release and its per-arch /app tarballs.
# Prints { "version", "releaseDate", "sources": [...] } on stdout.
set -euo pipefail
repo="tuna-os/gnome-extensions-store"
need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
asset() {
  jq -er --arg n "gnome-extensions-store-$1.tar.gz" \
    '[.assets[] | select(.name == $n) | .browser_download_url] | if length == 1 then .[0] else empty end' <<<"$rel" ||
    { echo "no $1 build in the latest release" >&2; exit 1; }
}
version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
x86="$(asset x86_64)"; arm="$(asset aarch64)"
jq -n --arg v "$version" --arg d "$date" --arg u "$x86" --arg ua "$arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"gnome-extensions-store.tar.gz", arch:"x86_64", url:$u}, {filename:"gnome-extensions-store.tar.gz", arch:"aarch64", url:$ua}]}'
