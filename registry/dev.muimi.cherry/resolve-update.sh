#!/usr/bin/env bash
# Update resolver for Cherry 3: its newest GitHub release and x86_64 tarball.
#
# The repository also releases Cherry 2 (Electron, tools.inane.cherry.electron
# here), and GitHub's "latest" stays on a 2.x release for the sake of Cherry
# 2's own updater. So this walks the list and takes the highest version from 3
# on, skipping 2.x and prereleases. If that release has no Linux tarball it
# fails, instead of settling on an older one.
set -euo pipefail

repo="muimidev/cherry"

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100")"

rel="$(jq '[.[] | select((.draft or .prerelease) | not)
            | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))
            | . + {parts: (.tag_name | ltrimstr("v") | split(".") | map(tonumber))}
            | select(.parts[0] >= 3)] | max_by(.parts)' <<<"$rels")"

version="$(jq -r '.tag_name // "" | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at // ""' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "Cherry-$version-linux-x86_64.tar.gz" \
        '.assets[]? | select(.name == $n) | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve cherry release" >&2; exit 1; }
echo "resolved cherry $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"cherry.tar.gz", url:$u}]}'
