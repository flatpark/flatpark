#!/usr/bin/env bash
# Update resolver for Open Northland.
#
# Prints the current version and the Linux x86_64 AppImage as JSON on stdout:
#   { "version": "0.9.0", "releaseDate": "2026-12-11",
#     "sources": [ { "filename": "OpenNorthland.AppImage", "url": "...", "size": "..." } ] }
# Logs go to stderr. No hashing and no manifest rewriting — FlatPark downloads
# the URL and computes the extra-data sha256/size when the pin changes. Size is
# reported from Content-Length so a re-cut behind the same versioned URL is
# re-pinned too.
#
# Upstream publishes Linux builds on opennorthland.org, not as GitHub release
# assets: the download page links the current AppImage and the releases page
# carries its date.
set -euo pipefail

site="https://opennorthland.org"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need grep; need sed; need awk; need head; need tr

page="$(curl -fsSL --max-time 30 "$site/download/")"
url="$(grep -oE 'https://opennorthland\.org/downloads/[0-9][^/"]*/OpenNorthland-[0-9][^/"]*-x86_64\.AppImage' <<<"$page" | head -n1)"
[ -n "$url" ] || { echo "failed to find the x86_64 AppImage on $site/download/" >&2; exit 1; }

file="${url##*/}"
version="${file#OpenNorthland-}"
version="${version%-x86_64.AppImage}"
case "$version" in
    ''|*[!0-9A-Za-z._+-]*) echo "unexpected AppImage name: $file" >&2; exit 1 ;;
esac
dir="${url#"$site/downloads/"}"
dir="${dir%%/*}"
[ "$dir" = "$version" ] || { echo "download URL directory '$dir' does not match version '$version'" >&2; exit 1; }

# Upstream's release date from the version's own release page. If the page has
# no <time datetime>, leave releaseDate out; update-pins dates the release then.
release="$(curl -fsSL --max-time 30 "$site/releases/$version/" || true)"
date="$(grep -oE '<time datetime="[0-9]{4}-[0-9]{2}-[0-9]{2}"' <<<"$release" | head -n1 | sed -E 's/.*datetime="([^"]+)".*/\1/' || true)"

size="$(curl -fsSIL --max-time 30 "$url" | tr -d '\r' | awk 'tolower($1) == "content-length:" { v = $2 } END { print v }')"
case "$size" in
    ''|*[!0-9]*) size="" ;;
esac

echo "resolved open northland $version ($date): $url" >&2

if [ -n "$date" ] && [ -n "$size" ]; then
    printf '{"version":"%s","releaseDate":"%s","sources":[{"filename":"OpenNorthland.AppImage","url":"%s","size":"%s"}]}\n' \
        "$version" "$date" "$url" "$size"
elif [ -n "$date" ]; then
    printf '{"version":"%s","releaseDate":"%s","sources":[{"filename":"OpenNorthland.AppImage","url":"%s"}]}\n' \
        "$version" "$date" "$url"
elif [ -n "$size" ]; then
    printf '{"version":"%s","sources":[{"filename":"OpenNorthland.AppImage","url":"%s","size":"%s"}]}\n' \
        "$version" "$url" "$size"
else
    printf '{"version":"%s","sources":[{"filename":"OpenNorthland.AppImage","url":"%s"}]}\n' \
        "$version" "$url"
fi
