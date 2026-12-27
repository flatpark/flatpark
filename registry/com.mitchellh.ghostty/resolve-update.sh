#!/usr/bin/env bash
# Update resolver for Ghostty: the newest published `ghostty-*` release of
# tuna-os/blueshell and its per-arch tarballs of the prebuilt /app tree
# (docs/ghostty-releases.md there). Those releases never become the
# repository's "latest" (that is Blueshell's own), so the list is read and
# filtered. Prints { "version", "releaseDate", "sources": [...] } on stdout;
# logs go to stderr. FlatPark downloads the URLs and computes sha256/size.
#
# Both arches must resolve to exactly one asset: a release missing aarch64
# fails rather than silently shipping one arch behind.
set -euo pipefail

repo="tuna-os/blueshell"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=50")"
rel="$(jq -c '[.[] | select(.draft == false and .prerelease == false
                      and (.tag_name | startswith("ghostty-")))]
              | sort_by(.published_at) | last // empty' <<<"$rels")"
[ -n "$rel" ] || { echo "no published ghostty-* release" >&2; exit 1; }

tag="$(jq -r '.tag_name' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
pick() {
  jq -r --arg re "$1" '[.assets[] | select(.name | test($re)) | .browser_download_url]
                       | if length == 1 then .[0] else empty end' <<<"$rel"
}
url="$(pick '^ghostty-.*-x86_64[.]tar[.]gz$')"
url_arm="$(pick '^ghostty-.*-aarch64[.]tar[.]gz$')"
[ -n "$url" ] && [ -n "$url_arm" ] || { echo "release $tag lacks one tarball per arch" >&2; exit 1; }

# Tag: ghostty-<upstream version>-<packaging commit>-r<run>a<attempt>. The
# version is the upstream release, then the run (so rebuilds sort), then the
# packaging commit.
version="$(sed -nE 's/^ghostty-([0-9]+[.][0-9]+[.][0-9]+)-([0-9a-f]{9})[0-9a-f]*-(r[0-9]+a[0-9]+)$/\1-\3-\2/p' <<<"$tag")"
[ -n "$version" ] || { echo "unexpected release tag: $tag" >&2; exit 1; }
echo "resolved ghostty $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"ghostty.tar.gz", arch:"x86_64", url:$u}, {filename:"ghostty.tar.gz", arch:"aarch64", url:$ua}]}'
