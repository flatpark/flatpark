#!/usr/bin/env bash
# Coffer's release .deb and the latest restic binaries.
set -euo pipefail

latest() {
  curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/$1/releases/latest"
}
asset() {
  jq -r --arg re "$2" '[.assets[] | select(.name | test($re)) | .browser_download_url][0] // empty' <<<"$1"
}

rel="$(latest MalteKiefer/coffer)"
restic="$(latest restic/restic)"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
deb="$(asset "$rel" '^coffer_[0-9.]+_all\.deb$')"
amd64="$(asset "$restic" '^restic_[0-9.]+_linux_amd64\.bz2$')"
arm64="$(asset "$restic" '^restic_[0-9.]+_linux_arm64\.bz2$')"

[ -n "$version" ] && [ -n "$deb" ] && [ -n "$amd64" ] && [ -n "$arm64" ] ||
  { echo "failed to resolve coffer or restic release" >&2; exit 1; }
echo "resolved coffer $version ($date): $deb" >&2

jq -n --arg v "$version" --arg d "$date" --arg deb "$deb" --arg x "$amd64" --arg a "$arm64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"coffer.deb", url:$deb},
     {filename:"restic.bz2", arch:"x86_64", url:$x},
     {filename:"restic.bz2", arch:"aarch64", url:$a}]}'
