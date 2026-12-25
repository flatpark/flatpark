#!/usr/bin/env bash
# Update resolver for Imladris on FlatPark.
#
# Prints the current version + the Flatpak /app tarballs as JSON on stdout:
#   { "version": "0.27.1", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "imladris-flatpak.tar.gz", "arch": "x86_64", "url": "..." },
#                  { "filename": "imladris-flatpak.tar.gz", "arch": "aarch64", "url": "..." } ],
#     "releaseUrl": "...", "releaseNotes": "<p>…</p>" }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time.
# Never fall back to .deb: FlatPark must always package the Flatpak build.
set -euo pipefail

repo="Antux912012/imladris"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
release_url="$(jq -r '.html_url // ""' <<<"$rel")"
url_x64="$(jq -r '.assets[] | select(.name | test("^io\\.github\\.Antux912012\\.Imladris-flatpak-x86_64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm64="$(jq -r '.assets[] | select(.name | test("^io\\.github\\.Antux912012\\.Imladris-flatpak-aarch64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url_x64" ] && [ -n "$url_arm64" ] || { echo "failed to resolve Imladris Flatpak archive release assets for x86_64 and aarch64 (refusing .deb fallback)" >&2; exit 1; }
echo "resolved imladris $version ($date): x86_64=$url_x64 aarch64=$url_arm64" >&2

# Lift this version's <description> out of upstream's metainfo at the tag.
# Best-effort on purpose: if the file moves, the tag is missing, or the version
# has no entry, the notes are simply omitted and the release still gets its
# details link. Notes are never worth failing an update over.
notes=""
meta_url="https://raw.githubusercontent.com/$repo/$tag/data/io.github.Antux912012.Imladris.metainfo.xml"
if meta="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$meta_url")"; then
    notes="$(printf '%s\n' "$meta" | awk -v v="$version" '
        index($0, "<release version=\"" v "\"") { rel = 1; next }
        rel && /<description>/  { desc = 1; next }
        rel && /<\/description>/ { exit }
        rel && /<\/release>/     { exit }
        desc { print }
    ')"
    [ -n "$notes" ] || echo "no <description> for $version in upstream metainfo" >&2
else
    echo "could not fetch upstream metainfo ($meta_url)" >&2
fi

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x64" --arg ua "$url_arm64" \
      --arg ru "$release_url" --arg rn "$notes" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"imladris-flatpak.tar.gz", arch:"x86_64", url:$ux},
     {filename:"imladris-flatpak.tar.gz", arch:"aarch64", url:$ua}
   ]}
   + (if $ru == "" then {} else {releaseUrl:$ru} end)
   + (if $rn == "" then {} else {releaseNotes:$rn} end)'
