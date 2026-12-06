#!/usr/bin/env bash
set -euo pipefail
repo="siddheshgunjal/TokenFlow"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at[:10]' <<<"$rel")"
release_url="$(jq -r '.html_url // ""' <<<"$rel")"
url="$(jq -r --arg name "TokenFlow-${version}-linux-x86_64.deb" '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"
arm="$(jq -r --arg name "TokenFlow-${version}-linux-aarch64.deb" '.assets[] | select(.name == $name) | .browser_download_url' <<<"$rel")"
[ -n "$version" ] && [ -n "$url" ] && [ -n "$arm" ] || { echo 'TokenFlow release asset missing' >&2; exit 1; }

# Upstream keeps release notes in its own metainfo (flatpak/), so lift this
# version's <description> off the tag verbatim. Best-effort: a moved file or a
# missing entry only drops the notes, never the update.
notes=""
meta_url="https://raw.githubusercontent.com/$repo/$tag/flatpak/io.github.siddheshgunjal.TokenFlow.metainfo.xml"
if meta="$(curl -fsSL "$meta_url")"; then
  notes="$(printf '%s\n' "$meta" | awk -v v="$version" '
    index($0, "<release version=\"" v "\"") { rel = 1; next }
    rel && /<description>/   { desc = 1; next }
    rel && /<\/description>/ { exit }
    rel && /<\/release>/     { exit }
    desc { print }
  ')"
  [ -n "$notes" ] || echo "no <description> for $version in upstream metainfo" >&2
else
  echo "could not fetch upstream metainfo ($meta_url)" >&2
fi

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg a "$arm" \
      --arg ru "$release_url" --arg rn "$notes" \
  '{version:$v,releaseDate:$d,sources:[{filename:"tokenflow.deb",arch:"x86_64",url:$u},{filename:"tokenflow.deb",arch:"aarch64",url:$a}]}
   + (if $ru == "" then {} else {releaseUrl:$ru} end)
   + (if $rn == "" then {} else {releaseNotes:$rn} end)'
