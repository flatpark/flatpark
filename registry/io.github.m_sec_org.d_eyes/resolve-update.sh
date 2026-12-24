#!/usr/bin/env bash
# Update resolver for D-Eyes: the latest GitHub release and its Linux agent
# executable. Prints { version, releaseDate, sources } on stdout; logs go to
# stderr. FlatPark downloads the URL and records the sha256/size itself.
set -euo pipefail

repo="m-sec-org/d-eyes"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

auth=()
[ -z "${GITHUB_TOKEN:-}" ] || auth=(-H "Authorization: Bearer $GITHUB_TOKEN")

rel="$(curl -fsSL --max-time 60 \
        "https://api.github.com/repos/$repo/releases/latest" "${auth[@]}")"

version="$(jq -r '.tag_name | sub("^v";"")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name == "d-eyes-agent_linux_amd64") | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve d-eyes agent release" >&2; exit 1; }
echo "resolved d-eyes $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"d-eyes-agent", url:$u}]}'
