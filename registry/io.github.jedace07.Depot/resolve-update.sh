#!/usr/bin/env bash
set -euo pipefail
# Depot attaches depot-linux-<arch>-flatpark.tar.gz to every release.
repo="jedace07/depot"
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$release")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$release" | cut -c1-10)"
asset() { jq -r --arg n "depot-linux-$1-flatpark.tar.gz" '.assets[] | select(.name == $n) | .browser_download_url' <<<"$release"; }
x86_64="$(asset x86_64)"
aarch64="$(asset aarch64)"
[ -n "$version" ] && [ -n "$x86_64" ] && [ -n "$aarch64" ] || { echo "failed to resolve Depot release" >&2; exit 1; }

# Depot keeps its release notes in its own metainfo, so lift this version's
# <description> off the tag. Best-effort: a moved file or a missing entry only
# drops the notes, never the update.
notes=""
meta_url="https://raw.githubusercontent.com/$repo/$tag/data/io.github.jedace07.Depot.metainfo.xml"
if meta="$(curl -fsSL "$meta_url")"; then
  notes="$(printf '%s\n' "$meta" | awk -v v="$version" '
    index($0, "<release version=\"" v "\"") { rel = 1; next }
    rel && /<description>/   { desc = 1; next }
    rel && /<\/description>/ { exit }
    rel && /<\/release>/     { exit }
    desc { print }
  ')"
  [ -n "$notes" ] || echo "no <description> for $version in Depot's metainfo" >&2
else
  echo "could not fetch Depot's metainfo ($meta_url)" >&2
fi

jq -n --arg version "$version" --arg releaseDate "$date" --arg x86_64 "$x86_64" --arg aarch64 "$aarch64" --arg notes "$notes" \
  '{version:$version, releaseDate:$releaseDate, releaseUrl:("https://github.com/jedace07/depot/releases/tag/v"+$version),
    sources:[{filename:"depot.tar.gz", arch:"x86_64", url:$x86_64}, {filename:"depot.tar.gz", arch:"aarch64", url:$aarch64}]}
   + (if $notes == "" then {} else {releaseNotes:$notes} end)'
