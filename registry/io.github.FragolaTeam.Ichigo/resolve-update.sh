#!/usr/bin/env bash
# Update resolver for Ichigo (FlatPark format: JSON on stdout, logs on stderr).
#
# Reads the latest stable GitHub release of FragolaTeam/Ichigo (`releases/latest` excludes drafts
# and prereleases). It downloads only the small ichigo-linux-x86_64.json metadata asset, never the
# application. It fails, and so keeps the current pin, when the release:
#   - is not tagged vX.Y.Z, or is older than the first relocatable version,
#   - lacks the tarball or its metadata,
#   - was built for another runtime than this package's manifest names,
#   - or its metadata disagrees with what GitHub reports for the tarball.
# It does not walk back to older releases: a release without Linux assets must be noticed.
set -euo pipefail

repo="FragolaTeam/Ichigo"
# The first version published with an installation tree.
min_version="1.0.0"
name="ichigo-linux-x86_64"
here="$(cd "$(dirname "$0")" && pwd)"
manifest="$here/io.github.FragolaTeam.Ichigo.yml"

die() { echo "resolve-update: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }
need curl; need jq; need sort

runtime="$(sed -n 's/^runtime:[[:space:]]*\([^[:space:]#]*\).*/\1/p' "$manifest")"
runtime_version="$(sed -n "s/^runtime-version:[[:space:]]*[\"']\{0,1\}\([^\"'[:space:]#]*\).*/\1/p" "$manifest")"
[ -n "$runtime" ] && [ -n "$runtime_version" ] || die "cannot read the runtime from $manifest"

rel="$(curl -fsSL --retry 2 --max-time 60 \
        ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        -H "Accept: application/vnd.github+json" \
        "https://api.github.com/repos/$repo/releases/latest")" \
    || die "cannot read the latest release of $repo (network, rate limit, or no stable release)"

tag="$(jq -r '.tag_name // empty' <<<"$rel")" || die "GitHub did not answer with JSON"
[[ "$tag" =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || die "latest release tag '$tag' is not vX.Y.Z"
version="${BASH_REMATCH[1]}"
[ "$(jq -r '.draft or .prerelease' <<<"$rel")" = false ] || die "$tag is a draft or a prerelease"
[ "$(printf '%s\n%s\n' "$min_version" "$version" | sort -V | head -n1)" = "$min_version" ] \
    || die "$tag is older than $min_version, the first version packaged as extra-data"

asset() { jq -c --arg n "$1" 'first(.assets[]? | select(.name == $n)) // empty' <<<"$rel"; }
tarball="$(asset "$name.tar.zst")"
metadata="$(asset "$name.json")"
[ -n "$tarball" ] || die "release $tag has no $name.tar.zst"
[ -n "$metadata" ] || die "release $tag has no $name.json"

info="$(curl -fsSL --retry 2 --max-time 60 --max-filesize 65536 \
        "$(jq -r '.browser_download_url' <<<"$metadata")")" \
    || die "cannot read $name.json of $tag"

jq -e --arg v "$version" --arg n "$name.tar.zst" '
    .schema == 1 and .name == $n and .version == $v and .arch == "x86_64"
    and ((.sha256 // "") | test("^[0-9a-f]{64}$"))
    and ((.size // 0) | type == "number" and . > 0)' <<<"$info" >/dev/null \
    || die "$name.json of $tag is invalid or describes another file or version"

built_for="$(jq -r '"\(.runtime)//\(.runtimeVersion)"' <<<"$info")"
[ "$built_for" = "$runtime//$runtime_version" ] \
    || die "$tag was built for $built_for, this package runs $runtime//$runtime_version"

sha256="$(jq -r '.sha256' <<<"$info")"
size="$(jq -r '.size' <<<"$info")"
[ "$(jq -r '.size' <<<"$tarball")" = "$size" ] || die "size of the uploaded tarball differs from $name.json"
digest="$(jq -r '.digest // empty' <<<"$tarball")"
[ -z "$digest" ] || [ "$digest" = "sha256:$sha256" ] \
    || die "digest of the uploaded tarball differs from $name.json"

echo "resolved Ichigo $version for $built_for" >&2
jq -n \
    --arg v "$version" \
    --arg d "$(jq -r '.published_at // "" | .[0:10]' <<<"$rel")" \
    --arg r "$(jq -r '.html_url // ""' <<<"$rel")" \
    --arg f "$name.tar.zst" \
    --arg u "$(jq -r '.browser_download_url' <<<"$tarball")" \
    --arg s "$sha256" \
    --argjson z "$size" \
    '{version: $v}
     + (if $d == "" then {} else {releaseDate: $d} end)
     + (if $r == "" then {} else {releaseUrl: $r} end)
     + {sources: [{filename: $f, arch: "x86_64", url: $u, sha256: $s, size: $z}]}'
