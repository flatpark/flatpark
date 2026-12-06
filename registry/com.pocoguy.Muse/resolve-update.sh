#!/usr/bin/env bash
# Update resolver for Muse (Mixtapes). Prints the app release first, then the
# two downloads it bundles, which have releases of their own: yt-dlp's
# standalone Linux build and the newest Node.js 24 LTS. update-pins.mjs re-pins
# a bundled download that moved without adding a <release> to the metainfo.
set -euo pipefail
repo=m-obeid/Mixtapes
# All app releases are prereleases; /latest excludes them. Ignore dependency tags.
releases="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=100")"
release="$(jq -ce '[.[] | select(.draft == false) | select(.tag_name | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}\\.[0-9]+$"))] | sort_by(.published_at) | last // error("no Mixtapes release")' <<<"$releases")"
version="$(jq -er '.tag_name' <<<"$release")"
asset="mixtapes-$version-x86_64.tar.zst"
url="$(jq -er --arg name "$asset" '[.assets[] | select(.name == $name)] | if length == 1 then .[0].browser_download_url else error("expected one x86_64 Linux tarball") end' <<<"$release")"
[[ "$url" == "https://github.com/$repo/releases/download/$version/$asset" ]] || { echo "unexpected artifact URL: $url" >&2; exit 1; }
date="$(jq -er '.published_at | split("T")[0]' <<<"$release")"

# yt-dlp: the newest stable release's standalone x86_64 binary.
ytdlp="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest)"
ytdlp_url="$(jq -er '
  if .draft != false or .prerelease != false then error("yt-dlp: latest release is a draft or prerelease")
  elif (.tag_name | test("^[0-9]+(\\.[0-9]+)*$") | not) then error("yt-dlp: unexpected tag " + .tag_name)
  else . end
  | .tag_name as $t
  | [.assets[] | select(.name == "yt-dlp_linux")]
  | if length != 1 then error("yt-dlp: expected one yt-dlp_linux asset")
    elif .[0].browser_download_url != "https://github.com/yt-dlp/yt-dlp/releases/download/\($t)/yt-dlp_linux" then error("yt-dlp: unexpected asset URL")
    else .[0].browser_download_url end' <<<"$ytdlp")"

# Node.js: the newest 24.x LTS with a linux-x64 build. nodejs.org publishes no
# size, so the sha256 from SHASUMS256.txt is what lets update-pins notice a
# re-cut archive.
node_version="$(curl -fsSL --max-time 60 https://nodejs.org/dist/index.json | jq -er '
  [.[] | select((.lts | type) == "string" and .lts != "")
       | select(.version | test("^v24\\.[0-9]+\\.[0-9]+$"))
       | select(.files | index("linux-x64"))]
  | if length == 0 then error("node: no 24.x LTS release") else . end
  | sort_by(.version | ltrimstr("v") | split(".") | map(tonumber)) | last.version')"
node_name="node-$node_version-linux-x64.tar.xz"
node_sha256="$(curl -fsSL --max-time 60 "https://nodejs.org/dist/$node_version/SHASUMS256.txt" |
  awk -v n="$node_name" '$2 == n || $2 == "*" n { print $1; c++ } END { exit c == 1 ? 0 : 1 }')" ||
  { echo "node: expected one checksum for $node_name" >&2; exit 1; }
[[ "$node_sha256" =~ ^[0-9a-f]{64}$ ]] || { echo "node: invalid checksum for $node_name" >&2; exit 1; }
echo "resolved Mixtapes $version, yt-dlp $(jq -r .tag_name <<<"$ytdlp"), node $node_version" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg y "$ytdlp_url" \
  --arg n "https://nodejs.org/dist/$node_version/$node_name" --arg ns "$node_sha256" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"mixtapes.tar.zst", url:$u},
     {filename:"yt-dlp_linux", arch:"x86_64", url:$y},
     {filename:"node.tar.xz", arch:"x86_64", url:$n, sha256:$ns}
   ]}'
