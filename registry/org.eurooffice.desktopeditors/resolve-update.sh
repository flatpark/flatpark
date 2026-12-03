#!/usr/bin/env bash
# Update resolver for Euro-Office Desktop Editors.
#
# Prints the current version + the official amd64 Debian package as JSON on stdout:
#   { "version": "9.3.5-2", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "euro-office.deb", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# Read releases/latest (which skips prereleases) and fail when its amd64
# Debian package is missing instead of settling on an older release. The
# version is the one in the package name (9.3.8-0), not the tag. The krb5-gss
# prebuilt used by this package is available only for x86_64.
set -euo pipefail

repo="Euro-Office/DesktopEditors"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

picked="$(jq -c '
  [ .published_at as $p
    | .assets[]
    | select(.name | test("^euro-office-euro-office_[0-9].*_amd64\\.deb$"))
    | {name: .name, url: .browser_download_url, published: $p}
  ] | if length == 1 then .[0] else empty end
' <<<"$rel")"

[ -n "$picked" ] || { echo "failed to resolve Euro-Office release" >&2; exit 1; }

asset="$(jq -r '.name' <<<"$picked")"
url="$(jq -r '.url' <<<"$picked")"
date="$(jq -r '.published' <<<"$picked" | cut -c1-10)"
version="$(sed -n 's/^euro-office-euro-office_\(.*\)_amd64\.deb$/\1/p' <<<"$asset")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Euro-Office release" >&2; exit 1; }
echo "resolved Euro-Office $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"euro-office.deb", url:$u}]}'
