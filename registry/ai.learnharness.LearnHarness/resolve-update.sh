#!/usr/bin/env bash
# Update resolver for LearnHarness: the latest GitHub release and its x86_64 AppImage.
set -euo pipefail

repo="amosblomqvist/learnharness"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^LearnHarness-[0-9][^/]*-x86_64\\.AppImage$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve learnharness release" >&2; exit 1; }
echo "resolved learnharness $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"learnharness.AppImage", url:$u}]}'
