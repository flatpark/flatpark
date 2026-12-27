#!/usr/bin/env bash
# Update resolver for CrealityPrint.
#
# Prints the latest version, release date and the official Linux x86_64
# AppImage as JSON on stdout; logs go to stderr. Hashing and manifest rewriting
# are handled by FlatPark's update automation.
#
# Releases are tagged v<version>. Asset names have varied a lot between
# releases: alongside the plain build,
# CrealityPrint-V<version>.<build>-x86_64-Release.AppImage, some releases carry
# distro-specific (ubuntu2204/ubuntu2404), Wayland or Flatpak-tuned Beta
# AppImages, sometimes with a newer build number than the tag. Only the plain
# Release name is accepted; a release that drops the plain build fails instead
# of shipping a variant.
#
# A release can carry several plain builds: v7.3.0 has .6149, .6151 and .6157,
# re-uploaded fixes under the same tag. The highest build is the current one,
# and the version reported is <tag>.<build>, so a later re-upload under the
# same tag still counts as an update.
#
# Pre-releases count. Creality publishes a finished release as a GitHub
# pre-release first and promotes it to Latest days later (v7.3.3: full release
# notes, the plain -Release AppImage, marked pre-release), so /releases/latest
# lags the real release. The resolver therefore takes the release with the
# highest v<digits> tag, pre-release or not, instead of /releases/latest.
# Creality's real betas are tagged v<version>-Beta, which that tag pattern
# excludes; `tools` is a pre-release with no version tag.
#
# Like /releases/latest, it then requires the plain build in that one release
# and fails if it is missing, rather than walking back to an older release that
# still matches: a renamed asset must fail, not settle on the current pin.
# Upstream uploads the AppImage hours after the Windows installer (v7.3.3: ~12
# hours), so a sweep in that window fails once and passes on the next.
set -euo pipefail

repo="CrealityOfficial/CrealityPrint"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=30")"

# Highest non-draft v<digits.dots> tag; the API's list order is by tag
# creation, so sort by version, not position.
rel="$(jq -c '
  [.[] | select(.draft | not)
   | . + {t: (.tag_name | ltrimstr("v") | ltrimstr("V"))}
   | select(.t | test("^[0-9]+(\\.[0-9]+)*$"))]
  | sort_by(.t | split(".") | map(tonumber)) | last // empty' <<<"$releases")"
[ -n "$rel" ] || { echo "no v<version> release found" >&2; exit 1; }

tag="$(jq -r '.t' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset="$(jq -c --arg t "$tag" '
  [.assets[]
   | (.name | capture("^CrealityPrint-V(?<v>[0-9.]+)-x86_64-Release\\.AppImage$")) as $m
   | select($m.v | startswith($t + "."))
   | {build: ($m.v | ltrimstr($t + ".") | tonumber), v: $m.v, url: .browser_download_url}]
  | sort_by(.build) | last // empty' <<<"$rel")"
[ -n "$asset" ] || {
  echo "v$tag has no CrealityPrint-V$tag.<build>-x86_64-Release.AppImage (not uploaded yet, or renamed)" >&2
  exit 1
}
version="$(jq -r '.v' <<<"$asset")"
url="$(jq -r '.url' <<<"$asset")"

[ -n "$version" ] && [ -n "$date" ] && [ -n "$url" ] || {
  echo "failed to resolve CrealityPrint release" >&2
  exit 1
}
echo "resolved CrealityPrint $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"crealityprint.AppImage", url:$u}]}'
