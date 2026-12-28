#!/usr/bin/env bash
# Update resolver for Registry Spy: prints the latest release and its Linux
# x86_64 tarball as JSON on stdout. Logs go to stderr.
set -euo pipefail

repo="andyjsmith/Registry-Spy"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux bundle is registryspy_<version>_linux.tar.gz; the portable bare
# executable and the macOS/Windows assets are not packaged.
url="$(jq -r '.assets[] | select(.name | test("^registryspy_[0-9][^/]*_linux\\.tar\\.gz$")) | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ "$version" != "null" ] && [ -n "$url" ] || { echo "failed to resolve Registry Spy release" >&2; exit 1; }
[ "$(wc -l <<<"$url")" -eq 1 ] || { echo "expected exactly one Linux tarball, got:" >&2; echo "$url" >&2; exit 1; }
echo "resolved Registry Spy $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"registryspy.tar.gz", url:$u}]}'
