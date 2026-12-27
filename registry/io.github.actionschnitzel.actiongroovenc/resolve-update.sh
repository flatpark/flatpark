#!/usr/bin/env bash
# Update resolver for ActionGrooveNC: the latest GitHub release and its
# architecture-independent Linux archive.
set -euo pipefail

repo="actionschnitzel/actiongroovenc"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^actiongroovenc-[0-9][^/]*-linux-any\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve actiongroovenc release" >&2; exit 1; }
echo "resolved actiongroovenc $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"actiongroovenc.tar.gz", url:$u}]}'
