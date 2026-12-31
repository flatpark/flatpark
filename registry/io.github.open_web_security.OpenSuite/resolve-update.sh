#!/usr/bin/env bash
# Update resolver for Open Suite: prints the latest release and its Linux
# x86_64 and arm64 AppImages as JSON on stdout. Logs go to stderr.
#
# The arm64 AppImage has no bundled Chromium (upstream expects a host install),
# so aarch64 also gets Google Chrome for Testing's current Stable linux-arm64
# browser and the chromedriver of the same version, from the official
# last-known-good versions endpoint. apply_extra.sh stages them where the x86_64
# AppImage carries its own.
set -euo pipefail

repo="open-web-security/open-suite"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Releases are timestamp tags such as 20261227-200245; the Linux builds are
# opensuite-linux-x64.appimage and opensuite-linux-arm64.appimage.
[[ "$version" =~ ^[0-9]{8}-[0-9]{6}$ ]] || { echo "unexpected Open Suite release tag: $version" >&2; exit 1; }

source_json() {
  local arch="$1" asset="$2"
  local url sha size
  url="$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
  sha="$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .digest // ""' <<<"$rel" | sed 's/^sha256://')"
  size="$(jq -r --arg n "$asset" '.assets[] | select(.name == $n) | .size' <<<"$rel")"
  [ -n "$url" ] || { echo "failed to resolve Open Suite asset: $asset" >&2; exit 1; }
  if [[ "$sha" =~ ^[0-9a-f]{64}$ ]] && [[ "$size" =~ ^[0-9]+$ ]]; then
    jq -n --arg a "$arch" --arg u "$url" --arg s "$sha" --argjson n "$size" \
      '{filename:"opensuite.appimage", arch:$a, url:$u, sha256:$s, size:$n}'
  else
    jq -n --arg a "$arch" --arg u "$url" \
      '{filename:"opensuite.appimage", arch:$a, url:$u}'
  fi
}

src_x86="$(source_json x86_64 opensuite-linux-x64.appimage)"
src_arm="$(source_json aarch64 opensuite-linux-arm64.appimage)"

cft="$(curl -fsSL https://googlechromelabs.github.io/chrome-for-testing/last-known-good-versions-with-downloads.json)"
src_chrome="$(jq -ce '.channels.Stable as $s
  | ([$s.downloads.chrome[]? | select(.platform == "linux-arm64") | .url]) as $c
  | ([$s.downloads.chromedriver[]? | select(.platform == "linux-arm64") | .url]) as $d
  | if ($c | length) == 1 and ($d | length) == 1 then
      [{filename:"chrome.zip", arch:"aarch64", url:$c[0]},
       {filename:"chromedriver.zip", arch:"aarch64", url:$d[0]}]
    else error("no Chrome for Testing Stable linux-arm64 chrome + chromedriver") end' <<<"$cft")"
echo "resolved Open Suite $version ($date), Chrome for Testing $(jq -r '.channels.Stable.version' <<<"$cft") for aarch64" >&2

jq -n --arg v "$version" --arg d "$date" --argjson x "$src_x86" --argjson a "$src_arm" --argjson c "$src_chrome" \
  '{version:$v, releaseDate:$d, releaseUrl:("https://github.com/open-web-security/open-suite/releases/tag/" + $v), sources:([$x, $a] + $c)}'
