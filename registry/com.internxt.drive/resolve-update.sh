#!/usr/bin/env bash
# Update resolver for Internxt Drive.
#
# Prints the latest release and its x86_64 .deb as JSON on stdout; logs go to
# stderr. Upstream publishes the Linux client from its own repository
# (internxt/drive-desktop-linux); the Windows client has a separate one.
set -euo pipefail

repo="internxt/drive-desktop-linux"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

# Tags are "v2.7.1" and, before 2.7.0, bare "2.6.2".
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# internxt_<version>_amd64.deb; anchored so the .rpm and AppImage are excluded.
url="$(jq -r '.assets[] | select(.name | test("^internxt_[0-9.]+_amd64\\.deb$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve Internxt Drive release" >&2; exit 1; }
echo "resolved internxt $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"internxt.deb", url:$u}]}'
