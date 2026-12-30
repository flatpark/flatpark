#!/usr/bin/env bash
set -euo pipefail
# Upskale attaches upskale-linux-<arch>-flatpark.tar.gz to every release.
repo="jedace07/upskale"
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$release")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$release" | cut -c1-10)"
x86_64="$(jq -r '.assets[] | select(.name == "upskale-linux-x86_64-flatpark.tar.gz") | .browser_download_url' <<<"$release")"
[ -n "$version" ] && [ -n "$x86_64" ] || { echo "failed to resolve Upskale release" >&2; exit 1; }

# Upskale keeps its release notes in its own metainfo, so lift this version's
# <description> off the tag. Best-effort: a moved file or a missing entry only
# drops the notes, never the update.
notes=""
meta_url="https://raw.githubusercontent.com/$repo/$tag/flatpak/io.github.jedace07.Upskale.metainfo.xml"
if meta="$(curl -fsSL "$meta_url")"; then
  notes="$(printf '%s\n' "$meta" | awk -v v="$version" '
    index($0, "<release version=\"" v "\"") { rel = 1; next }
    rel && /<description>/   { desc = 1; next }
    rel && /<\/description>/ { exit }
    rel && /<\/release>/     { exit }
    desc { print }
  ')"
  [ -n "$notes" ] || echo "no <description> for $version in Upskale's metainfo" >&2
else
  echo "could not fetch Upskale's metainfo ($meta_url)" >&2
fi

jq -n --arg version "$version" --arg releaseDate "$date" --arg x86_64 "$x86_64" --arg notes "$notes" \
  '{version:$version, releaseDate:$releaseDate, releaseUrl:("https://github.com/jedace07/upskale/releases/tag/v"+$version),
    sources:[{filename:"upskale.tar.gz", arch:"x86_64", url:$x86_64}]}
   + (if $notes == "" then {} else {releaseNotes:$notes} end)'
