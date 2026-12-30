#!/usr/bin/env bash
# Update resolver for Antigravity (the agent command center, "antigravity-hub").
#
# Upstream publishes no version page, but it does publish the electron-updater
# feed the app itself checks: resources/app-update.yml sets the base URL and the
# app sets a `latest-<arch>` channel, which on Linux resolves to the file below.
# That YAML carries the version and the opaque build id, and every asset of a
# release shares one directory — so the tarball is that directory with the
# filename swapped. The feed lists only the AppImage and the .deb; we pin the
# .tar.gz that the download page links. There is no separate arm64 feed
# (latest-arm64-linux.yml and latest-arm-linux.yml return 404); the arm64
# tarball sits beside the x64 one under linux-arm/.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

feed="https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/manifest/latest-x64-linux.yml"
y="$(curl -fsSL "$feed")"

version="$(sed -n 's/^version:[[:space:]]*//p' <<<"$y" | head -n1)"
dir="$(grep -oE 'https://storage\.googleapis\.com/antigravity-public/antigravity-hub/[^/]+/linux-x64/' <<<"$y" | head -n1)"
[ -n "$version" ] && [ -n "$dir" ] || { echo "failed to resolve Antigravity release from $feed" >&2; exit 1; }

url_x64="${dir}Antigravity.tar.gz"
url_arm64="${dir/\/linux-x64\//\/linux-arm\/}Antigravity.tar.gz"
# -f so a release that ever stops shipping either tarball fails loudly here
# instead of pinning a URL that doesn't exist.
date="$(date -u -d "$(curl -fsSI "$url_x64" | sed -n 's/^[Ll]ast-[Mm]odified:[[:space:]]*//p' | tr -d '\r')" +%Y-%m-%d)"
curl -fsSI "$url_arm64" >/dev/null

echo "resolved Antigravity $version ($date): $url_x64 $url_arm64" >&2
jq -n --arg v "$version" --arg d "$date" --arg x "$url_x64" --arg a "$url_arm64" \
  '{version: $v, releaseDate: $d, sources: [
    {filename: "Antigravity.tar.gz", arch: "x86_64", url: $x},
    {filename: "Antigravity.tar.gz", arch: "aarch64", url: $a}
  ]}'
