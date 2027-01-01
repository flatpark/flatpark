#!/usr/bin/env bash
# Update resolver for Frpc-Desktop.
#
# Prints the current version + the Linux x86_64 .deb as JSON on stdout:
#   { "version": "2.2.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "frpc-desktop.deb", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# Upstream publishes only x86_64 Linux builds (.deb, .rpm, .AppImage), so the
# package is x86_64 only.
set -euo pipefail

repo="luckjiawei/frpc-desktop"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux .deb is the lone Frpc-Desktop_<version>_amd64.deb asset; the
# anchored pattern excludes its .deb.sig signature and the AppImage/rpm.
mapfile -t urls < <(jq -r '.assets[] | select(.name | test("^Frpc-Desktop_[0-9][0-9.]*_amd64\\.deb$")) | .browser_download_url' <<<"$rel")

[ -n "$version" ] && [ "${#urls[@]}" -eq 1 ] || { echo "failed to resolve frpc-desktop release (matches: ${#urls[@]})" >&2; exit 1; }
url="${urls[0]}"
echo "resolved frpc-desktop $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"frpc-desktop.deb", url:$u}]}'
