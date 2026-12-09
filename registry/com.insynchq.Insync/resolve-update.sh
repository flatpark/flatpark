#!/usr/bin/env bash
# Update resolver for Insync.
#
# Prints the current version + the Linux x86_64 .deb as JSON on stdout:
#   { "version": "3.9.11.60043", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "insync.deb", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size. The version is compared against
# the latest <release> in the AppStream metainfo.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# The download page links one URL per distribution release; each answers with
# a redirect to that release's versioned .deb on Insync's CDN. The package
# uses the Ubuntu 24.04 ("noble") build: its glibc requirement (2.39) is
# within the runtime's, and its bundled libwayland-client is new enough for the
# runtime's EGL drivers. (Insync's own beta Flatpak carries the 20.04 "focal"
# build.)
endpoint="https://dl.insynchq.com/linux/desktop/ubuntu/24.04"
codename="noble"

url="$(curl -fsS -o /dev/null -w '%{redirect_url}' "$endpoint")"

# Matched on the full versioned name, so a different distribution, arch or
# format behind the endpoint fails here instead of being pinned.
re="^https://cdn\.insynchq\.com/builds/linux/([0-9]+(\.[0-9]+)+)/insync_([0-9]+(\.[0-9]+)+)-${codename}_amd64\.deb$"
[[ "$url" =~ $re ]] || { echo "unexpected download URL: '$url'" >&2; exit 1; }
version="${BASH_REMATCH[1]}"
[ "${BASH_REMATCH[3]}" = "$version" ] \
    || { echo "directory ($version) and file name (${BASH_REMATCH[3]}) disagree: $url" >&2; exit 1; }

# No release feed: the file's Last-Modified is when the build was published.
# Without it, the release is dated the day the update is picked up.
modified="$(curl -fsSI "$url" 2>/dev/null | tr -d '\r' | sed -n 's/^[Ll]ast-[Mm]odified: //p' | head -n1 || true)"
date=""
[ -n "$modified" ] && date="$(date -u -d "$modified" +%F 2>/dev/null || true)"
[ -n "$date" ] || { echo "no Last-Modified for $url; leaving releaseDate out" >&2; }

echo "resolved insync $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, sources:[{filename:"insync.deb", url:$u}]} + (if $d == "" then {} else {releaseDate:$d} end)'
