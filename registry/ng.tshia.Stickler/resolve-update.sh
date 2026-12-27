#!/usr/bin/env bash
# Update resolver for Stickler.
#
# Prints the newest release and its download as JSON on stdout: the release's archive
# Stickler-<n>-x86_64-cp314.tar.gz (releases are numbered 1, 2, 3 …; the tag is v<n>). cp314 is
# the Python of org.gnome.Platform//51; when the runtime moves on, a release carries an archive
# for each Python for a while, and this name and the manifest's runtime change together.
# Logs go to stderr.
set -euo pipefail

repo="niklastshiang/stickler"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r --arg n "Stickler-${version}-x86_64-cp314.tar.gz" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel")"
[[ "$tag" =~ ^v[0-9]+$ ]] && [ -n "$url" ] || { echo "failed to resolve Stickler's release" >&2; exit 1; }

echo "resolved Stickler $version ($date): $url" >&2
jq -n --arg v "$version" --arg d "$date" --arg u "$url" '{
  version: $v,
  releaseDate: $d,
  releaseUrl: ("https://github.com/niklastshiang/stickler/releases/tag/v" + $v),
  sources: [
    {filename: "stickler.tar.gz", url: $u}
  ]
}'
