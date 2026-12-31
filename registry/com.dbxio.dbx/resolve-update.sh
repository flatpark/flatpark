#!/usr/bin/env bash
# Update resolver for DBX.
#
# Prints the current version + the Linux x86_64 and arm64 .debs as JSON on stdout:
#   { "version": "0.5.41", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "dbx.deb", "arch": "x86_64", "url": "..." },
#                  { "filename": "dbx.deb", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="t8y2/dbx"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux builds are the `DBX_<version>_{amd64,arm64}.deb` assets (the
# .rpm/.AppImage and the macOS/Windows builds are skipped). Since 0.6.84 the
# same release also carries `dbx-kylin_*_amd64.deb`, a GTK3/WebKitGTK 4.0 build
# for Kylin/UOS laid out differently, so anchor on the `DBX_` prefix. Prefer the
# exact `DBX_<version>_<arch>.deb`; some releases only carry the beta-named copy
# of the same bytes (`DBX_<version>-beta.<date>.<n>_<arch>.deb`).
pick() {
  local deb_arch="$1"
  jq -r --arg v "$version" --arg a "$deb_arch" '
    [.assets[] | select(.name | test("^DBX_.*_" + $a + "\\.deb$"))]
    | (map(select(.name == "DBX_\($v)_\($a).deb")) + .)[0] // empty
    | .name + "\t" + .browser_download_url' <<<"$rel"
}
IFS=$'\t' read -r asset_x86 url_x86 < <(pick amd64) || true
IFS=$'\t' read -r asset_arm url_arm < <(pick arm64) || true

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve dbx release" >&2; exit 1; }

# Upstream mirrors every release to its own CDN (dl.dbxio.com, Cloudflare-fronted
# and reachable at full speed from mainland China, unlike GitHub release assets).
# Same bytes as the GitHub asset; prefer it when the mirror already has this
# version, and fall back to GitHub when it lags behind a fresh release.
prefer_cdn() {
  local asset="$1" fallback="$2"
  local cdn="https://dl.dbxio.com/releases/v$version/$asset"
  if curl -fsSLI -o /dev/null "$cdn"; then
    printf '%s\n' "$cdn"
  else
    echo "cdn miss for $cdn, falling back to github" >&2
    printf '%s\n' "$fallback"
  fi
}
url_x86="$(prefer_cdn "$asset_x86" "$url_x86")"
url_arm="$(prefer_cdn "$asset_arm" "$url_arm")"

echo "resolved dbx $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"dbx.deb", arch:"x86_64", url:$u},
    {filename:"dbx.deb", arch:"aarch64", url:$ua}
  ]}'
