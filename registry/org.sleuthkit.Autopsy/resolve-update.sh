#!/usr/bin/env bash
# Update resolver for Autopsy.
#
# Autopsy 4.22.1 is the newest release this package can follow. Autopsy 4.23
# and newer require The Sleuth Kit 4.15, which upstream publishes only for
# Windows and as source; there is no official Linux package to supply the Java
# bindings and native libraries the installer checks for. FlatPark does not
# build apps from source. This resolver therefore follows the 4.22 line, which
# pairs with the official TSK 4.14.0 Linux package and Java 17. flatpark.yml's
# update.stale_ignore marks newer Autopsy lines as intentionally skipped.
#
# The Java runtime is a bundled download: Temurin 17's newest JDK for x86_64,
# glibc, HotSpot. It moves independently of Autopsy, and update-pins re-pins it
# without adding an Autopsy <release>. The JDK variant is used because Autopsy's
# JavaFX Swing viewers need jdk.unsupported.desktop, which Adoptium's JRE image
# omits.
#
# Prints:
#   { "version": "4.22.1", "releaseDate": "2025-04-15", "releaseUrl": "...",
#     "sources": [
#       { "filename": "autopsy.zip", "url": "..." },
#       { "filename": "temurin-jdk.tar.gz", "url": "..." } ] }
# Logs go to stderr. No hashing: update-pins reads the GitHub release assets'
# digest and size from the releases API.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

auth=()
[ -z "${GITHUB_TOKEN:-}" ] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")

# The newest stable 4.22 release, selected by its publication date rather than
# its position in the API list (a re-cut's tag can be created out of order).
releases="$(curl -fsSL --max-time 60 \
  "https://api.github.com/repos/sleuthkit/autopsy/releases?per_page=100" "${auth[@]}")"
release="$(jq -c '
  [.[] | select(.draft == false and .prerelease == false
                 and (.tag_name | test("^autopsy-4\\.22\\.[0-9]+$")))]
  | max_by(.published_at)
' <<<"$releases")"
[ "$release" != null ] || { echo "no Autopsy 4.22 release found" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("autopsy-")' <<<"$release")"
release_date="$(jq -r '.published_at | .[0:10]' <<<"$release")"
release_url="$(jq -r '.html_url' <<<"$release")"

# Match the Linux ZIP tightly, including the optional _v2 re-cut suffix.
zip_url="$(jq -r --arg v "$version" '
  ($v | gsub("\\."; "\\.")) as $re |
  [.assets[] | select(.name == ("autopsy-" + $v + ".zip")
                      or (.name | test("^autopsy-" + $re + "_v[0-9]+\\.zip$")))]
  | if length == 1 then .[0].browser_download_url
    else error("expected exactly one Linux ZIP for autopsy-" + $v) end
' <<<"$release")"
[ -n "$zip_url" ] || { echo "no Linux ZIP for Autopsy $version" >&2; exit 1; }

# Temurin 17: the newest stable release of the Java major this Autopsy line
# needs, with exactly one JDK tarball for x86_64 glibc HotSpot.
jdk_release="$(curl -fsSL --max-time 60 \
  "https://api.github.com/repos/adoptium/temurin17-binaries/releases/latest" "${auth[@]}")"
jdk_url="$(jq -r '
  [.assets[] | select(.name | test("^OpenJDK17U-jdk_x64_linux_hotspot_.*\\.tar\\.gz$"))]
  | if length == 1 then .[0].browser_download_url
    else error("expected exactly one Temurin 17 Linux x86_64 JDK tarball") end
' <<<"$jdk_release")"
[ -n "$jdk_url" ] || { echo "no Temurin 17 Linux JDK asset" >&2; exit 1; }

echo "resolved Autopsy $version ($release_date): $zip_url" >&2
echo "resolved Temurin 17 JDK: $jdk_url" >&2

jq -n \
  --arg v "$version" \
  --arg d "$release_date" \
  --arg r "$release_url" \
  --arg u "$zip_url" \
  --arg j "$jdk_url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r,
    sources:[{filename:"autopsy.zip", url:$u},
             {filename:"temurin-jdk.tar.gz", url:$j}]}'
