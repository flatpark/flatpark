#!/usr/bin/env bash
# Update resolver for Scribe.
#
# Prints the latest release and its FlatPark tarballs as JSON on stdout:
#   { "version": "0.4.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "scribe-app.tar.xz", "arch": "x86_64", "url": "..." },
#                  { "filename": "scribe-app.tar.xz", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing: update-pins reads the asset's digest and size
# from the releases API.
set -euo pipefail

repo="tduarte/Scribe"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Since 0.4.0 each release carries, per architecture, a single-file bundle
# for direct installs (scribe.flatpak, scribe-aarch64.flatpak) and
# scribe-flatpark-<arch>.tar.xz, the /app tree out of the same build,
# published for this package. Only the tarballs can be staged here. A release
# missing either fails rather than falling back to an older one.
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

# `// empty`: without it a missing field comes out as the string "null",
# which the checks below would let through.
version="$(jq -r '.tag_name // empty | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at // empty' <<<"$rel" | cut -c1-10)"
asset_url() {
  jq -r --arg a "scribe-flatpark-$1.tar.xz" \
    '.assets[] | select(.name == $a) | .browser_download_url' <<<"$rel" | head -n1
}
url_x86_64="$(asset_url x86_64)"
url_aarch64="$(asset_url aarch64)"

[ -n "$version" ] || { echo "the latest release has no tag_name" >&2; exit 1; }
[ -n "$date" ] || { echo "release $version has no published_at" >&2; exit 1; }
[ -n "$url_x86_64" ] || { echo "release $version has no scribe-flatpark-x86_64.tar.xz" >&2; exit 1; }
[ -n "$url_aarch64" ] || { echo "release $version has no scribe-flatpark-aarch64.tar.xz" >&2; exit 1; }
echo "resolved scribe $version ($date): $url_x86_64 $url_aarch64" >&2

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"scribe-app.tar.xz", arch:"x86_64",  url:$ux},
     {filename:"scribe-app.tar.xz", arch:"aarch64", url:$ua}]}'
