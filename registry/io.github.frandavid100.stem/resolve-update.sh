#!/usr/bin/env bash
# Update resolver for Stem.
#
# Prints the newest release + its app-tree tarball per arch as JSON on stdout:
#   { "version": "0.1.0-alpha.7", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "stem-app.tar.xz", "arch": "x86_64",  "url": "..." },
#                  { "filename": "stem-app.tar.xz", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting: update-pins reads the
# asset's digest and size from the releases API. The version is compared
# against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="frandavid100/stem"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# Every Stem release so far is a prerelease (0.1.0-alpha.N) and those are meant
# to be followed, so this reads the release list, not releases/latest, which
# skips prereleases and would return nothing. Drafts are never listed to
# anonymous callers but are filtered anyway. Only a release that carries the
# FlatPark tarball for both arches counts, so both always move together: until
# upstream has added both, the current pin is kept. A -windows.N / -macos.N
# follow-up release carries only its platform's build, so it is skipped too.
# Of the rest, the most recently published wins (not the list's order).
rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=20")"

# Per release: the .flatpak bundle for direct download, checksums, and
# Stem-<version>-flatpark-<arch>.tar.xz, the /app tree out of that arch's
# bundle, published for this package. Only those are staged here.
rel="$(jq -c '[.[] | select(.draft | not)
               | select(any(.assets[]; .name | test("^Stem-.+-flatpark-x86_64\\.tar\\.xz$")))
               | select(any(.assets[]; .name | test("^Stem-.+-flatpark-aarch64\\.tar\\.xz$")))]
             | sort_by(.published_at) | last // empty' <<<"$rels")"
[ -n "$rel" ] || { echo "no stem release carries the -flatpark- tarball for both arches" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset_url() {
  jq -r --arg a "$1" '.assets[] | select(.name | test("^Stem-.+-flatpark-" + $a + "\\.tar\\.xz$"))
                      | .browser_download_url' <<<"$rel" | head -n1
}
url_x86_64="$(asset_url x86_64)"
url_aarch64="$(asset_url aarch64)"

[ -n "$version" ] && [ -n "$url_x86_64" ] && [ -n "$url_aarch64" ] || { echo "failed to resolve stem release" >&2; exit 1; }
echo "resolved stem $version ($date): $url_x86_64 $url_aarch64" >&2

# Notes are optional: a missing tag file, a changed upstream XML layout or an
# invalid fragment must never prevent the existing binary update from landing.
# Read only the matching release description from Stem's own metainfo;
# update-pins validates this fragment through its existing releaseNotes path.
tag="$(jq -r '.tag_name' <<<"$rel")"
release_url="$(jq -r '.html_url' <<<"$rel")"
notes=""
if metainfo="$(curl -fsSL --connect-timeout 5 --max-time 20 --max-filesize 1048576 \
    "https://raw.githubusercontent.com/$repo/$tag/data/io.github.frandavid100.stem.metainfo.xml")"; then
  if ! notes="$(jq -erRs --arg v "$version" '
    [capture("<release\\s+[^>]*\\bversion=\"(?<version>[^\"]+)\"[^>]*>(?<body>[\\s\\S]*?)</release>"; "g")
     | select(.version == $v)
     | .body
     | capture("<description>(?<notes>[\\s\\S]*?)</description>")
     | .notes
     | select(test("\\S"))]
    | if length == 1 then .[0] else empty end
  ' <<<"$metainfo")"; then
    notes=""
    echo "warning: no unambiguous release notes for stem $version; updating without notes" >&2
  fi
else
  echo "warning: could not fetch stem $version metainfo; updating without notes" >&2
fi

jq -n --arg v "$version" --arg d "$date" --arg ux "$url_x86_64" --arg ua "$url_aarch64" \
  --arg r "$release_url" --arg n "$notes" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"stem-app.tar.xz", arch:"x86_64",  url:$ux},
     {filename:"stem-app.tar.xz", arch:"aarch64", url:$ua}
   ], releaseUrl:$r}
   + (if $n == "" then {} else {releaseNotes:$n} end)'
