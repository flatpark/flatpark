#!/usr/bin/env bash
# Resolve the newest published tldraw offline release and its exact amd64
# Debian package. FlatPark computes and rewrites the managed SHA-256 and size
# pins; this script only resolves the version and the download URL.
set -euo pipefail

# Upstream renamed the repo tldraw/tldraw-offline -> tldraw/tldraw-office in
# v1.24.0; the API now returns the new name in every download URL.
repo=tldraw/tldraw-office
need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -er '.tag_name | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))' <<<"$release")"
version="${tag#v}"
date="$(jq -er '.published_at | split("T")[0]' <<<"$release")"

# The asset names are version-independent, so match them exactly: x86_64 uses
# the .deb and ARM64 uses the AppImage (no arm64 .deb is published).
# v1.24.0 also renamed the asset (tldraw-offline-* -> tldraw-office-*).
asset="tldraw-office-linux-amd64.deb"
arm64_asset="tldraw-office-linux-arm64.AppImage"
url="$(jq -er --arg name "$asset" \
  '[.assets[] | select(.name == $name)] | if length == 1 then .[0].browser_download_url else error("expected exactly one amd64 .deb") end' \
  <<<"$release")"
arm64_url="$(jq -er --arg name "$arm64_asset" \
  '[.assets[] | select(.name == $name)] | if length == 1 then .[0].browser_download_url else error("expected exactly one arm64 AppImage") end' \
  <<<"$release")"

[[ "$url" == "https://github.com/$repo/releases/download/$tag/$asset" ]] || {
  echo "refusing unexpected release asset URL: $url" >&2
  exit 1
}
[[ "$arm64_url" == "https://github.com/$repo/releases/download/$tag/$arm64_asset" ]] || {
  echo "refusing unexpected release asset URL: $arm64_url" >&2
  exit 1
}
echo "resolved tldraw office $version ($date): $url, $arm64_url" >&2
jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg a "$arm64_url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"tldraw-offline.deb", arch:"x86_64", url:$u}, {filename:"tldraw-offline.AppImage", arch:"aarch64", url:$a}]}'
