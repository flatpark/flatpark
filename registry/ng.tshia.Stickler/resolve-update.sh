#!/usr/bin/env bash
# Update resolver for Stickler.
#
# Prints the newest release and its downloads as JSON on stdout, one source per architecture under
# the same filename: the release's archives Stickler-<n>-x86_64-cp314.tar.gz and
# Stickler-<n>-aarch64-cp314.tar.gz (releases are numbered 1, 2, 3 …; the tag is v<n>). cp314 is
# the Python of org.gnome.Platform//51; when the runtime moves on, a release carries an archive
# for each Python for a while, and this name and the manifest's runtime change together.
# Logs go to stderr.
#
# releaseNotes is the body of this release's <description> in Stickler's own MetaInfo at the tag:
# without it FlatPark's page and the Software app show the version with no word on what is new.
# Notes that cannot be read never hold an update back.
set -euo pipefail

repo="niklastshiang/stickler"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
tag="$(jq -r '.tag_name' <<<"$rel")"
version="${tag#v}"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg n "Stickler-${version}-$1-cp314.tar.gz" \
        '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel"
}
x86_64="$(asset x86_64)"
aarch64="$(asset aarch64)"
[[ "$tag" =~ ^v[0-9]+$ ]] && [ -n "$x86_64" ] && [ -n "$aarch64" ] || { echo "failed to resolve Stickler's release" >&2; exit 1; }

metainfo="$(curl -fsSL --retry 2 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        -H "Accept: application/vnd.github.raw+json" \
        "https://api.github.com/repos/$repo/contents/packaging/ng.tshia.Stickler.metainfo.xml?ref=$tag")" \
        || metainfo=""
notes="$(awk -v version="version=\"$version\"" '
  /<release / { ours = index($0, version) > 0 }
  /<\/description>/ { inside = 0 }
  inside { print }
  ours && /<description>/ { inside = 1 }
' <<<"$metainfo")"
[ -n "$notes" ] || echo "no release notes for Stickler $version in its MetaInfo" >&2

echo "resolved Stickler $version ($date): $x86_64 $aarch64" >&2
jq -n --arg v "$version" --arg d "$date" --arg x "$x86_64" --arg a "$aarch64" \
        --arg notes "$notes" '{
  version: $v,
  releaseDate: $d,
  releaseUrl: ("https://github.com/niklastshiang/stickler/releases/tag/v" + $v),
  sources: [
    {filename: "stickler.tar.gz", arch: "x86_64", url: $x},
    {filename: "stickler.tar.gz", arch: "aarch64", url: $a}
  ]
} + (if $notes == "" then {} else {releaseNotes: $notes} end)'
