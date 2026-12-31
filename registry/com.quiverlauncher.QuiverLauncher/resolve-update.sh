#!/usr/bin/env bash
# Update resolver for Quiver Launcher: the latest GitHub release and its x86_64
# and aarch64 AppImages. Prints { "version", "releaseDate", "sources": [...] } on stdout;
# logs go to stderr. FlatPark reads the sha256/size from the releases API itself.
set -euo pipefail

repo="QuiverLauncher/quiver-launcher"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# releases/latest skips the betas, which upstream cuts in bursts ahead of each
# stable release.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The release also carries the Windows, macOS and Android builds, upstream's
# own .flatpak bundle and a .sig beside each. Quiver Launcher 3's AppImage was
# QuiverLauncher-linux-x64.AppImage, so a 3.x point release can't match.
url_x86="$(jq -r '.assets[] | select(.name | test("^QuiverLauncher_[^/]*_amd64\\.AppImage$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name | test("^QuiverLauncher_[^/]*_aarch64\\.AppImage$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve Quiver Launcher release" >&2; exit 1; }
echo "resolved Quiver Launcher $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"quiver.AppImage", arch:"x86_64", url:$u},
    {filename:"quiver.AppImage", arch:"aarch64", url:$ua}
  ]}'
