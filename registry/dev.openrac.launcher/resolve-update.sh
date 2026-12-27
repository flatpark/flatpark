#!/usr/bin/env bash
# Update resolver for OpenRAC Launcher.
#
# OpenRAC/OpenRAC releases several products from one repository: the launcher
# (launcher-v<version>), the Mod SDK (sdk-v<version>, a zip), decompilation
# facts and the launcher's development builds (launcher-dev-<branch>, marked
# prerelease). Only launcher-v releases are this package, so the list is walked
# for the newest of them by publish date; releases/latest is not relied on,
# since any product's release could be marked latest.
set -euo pipefail

repo="OpenRAC/OpenRAC"

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100")"

rel="$(jq -c '[.[] | select(.draft | not) | select(.prerelease | not)
               | select(.tag_name | test("^launcher-v[0-9]+\\.[0-9]+\\.[0-9]+$"))]
              | sort_by(.published_at) | last // empty' <<<"$rels")"
[ -n "$rel" ] || { echo "no launcher-v release found" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("launcher-v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() { jq -r --arg re "$1" '.assets[] | select(.name | test($re)) | .browser_download_url' <<<"$rel"; }
# OpenRAC.Launcher_<version>_amd64.deb and _arm64.deb; one of each.
x86="$(asset '^OpenRAC\.Launcher_[0-9.]+_amd64\.deb$')"
arm="$(asset '^OpenRAC\.Launcher_[0-9.]+_arm64\.deb$')"
[ "$(printf '%s\n' "$x86" | grep -c .)" -eq 1 ] && [ "$(printf '%s\n' "$arm" | grep -c .)" -eq 1 ] || {
  echo "expected one amd64 and one arm64 .deb in launcher-v$version" >&2
  exit 1
}
echo "resolved OpenRAC Launcher $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg x "$x86" --arg a "$arm" \
  --arg r "https://github.com/$repo/releases/tag/launcher-v$version" \
  '{version:$v, releaseDate:$d, releaseUrl:$r,
    sources:[{filename:"app.deb", arch:"x86_64", url:$x},
             {filename:"app.deb", arch:"aarch64", url:$a}]}'
