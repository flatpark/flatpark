#!/usr/bin/env bash
# Update resolver for JupyterLab Desktop: the latest release's Debian x64 .deb.
# releases/latest skips prereleases (upstream publishes release candidates as
# prereleases). Prints JSON on stdout, logs on stderr.
set -euo pipefail

repo="jupyterlab/jupyterlab-desktop"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

# Tags look like v4.6.3-1; the -1 is upstream's packaging revision and stays
# in the version so a re-cut (-2) is picked up.
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name == "JupyterLab-Setup-Debian-x64.deb") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve jupyterlab-desktop release" >&2; exit 1; }
echo "resolved jupyterlab-desktop $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"jupyterlab.deb", url:$u}]}'
