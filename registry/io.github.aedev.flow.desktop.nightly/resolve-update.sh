#!/usr/bin/env bash
# Update resolver for Flow Nightly.
#
# Prints the newest nightly build, its date, the official Linux .deb for
# x86_64 and aarch64, and the newest Node.js 24 LTS for each arch as JSON on
# stdout; logs go to stderr. Hashing and manifest rewriting are handled by
# FlatPark's update automation.
#
# Upstream rebuilds main every night into the rolling `nightly` prerelease and
# replaces its files each time, so a URL under that tag stops working at the
# next build. A build published under a tag of its own as well keeps its URL,
# so among the releases carrying the newest build that one is preferred, and
# the rolling tag is the fallback. Builds are ordered by the run number in the
# asset name (Flow-Nightly_0.1.0-nightly.<run>_linux-x64.deb), never by tag.
set -euo pipefail

repo="Flow-Tube/Flow-Desktop"
auth=(${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"})

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

releases="$(curl -fsSL "${auth[@]}" \
  "https://api.github.com/repos/$repo/releases?per_page=50")"

# One candidate per release that carries both nightly .debs of one build.
pick="$(jq -c '
  [ .[] | select(.draft == false)
    | .tag_name as $tag
    | [.assets[] | select(.name | test("^Flow-Nightly_[0-9.]+-nightly\\.[0-9]+_linux-(x64|arm64)\\.deb$"))] as $debs
    | ($debs | map(.name | capture("^Flow-Nightly_(?<v>[0-9.]+-nightly\\.(?<run>[0-9]+))_linux-(?<arch>x64|arm64)\\.deb$"))) as $parsed
    | select(($parsed | map(.v) | unique | length) == 1)
    | select(($parsed | map(.arch) | sort) == ["arm64", "x64"])
    | {
        tag: $tag,
        version: $parsed[0].v,
        run: ($parsed[0].run | tonumber),
        date: ($debs | map(.updated_at) | max | .[0:10]),
        x64: ($debs[] | select(.name | endswith("_linux-x64.deb")) | .browser_download_url),
        arm64: ($debs[] | select(.name | endswith("_linux-arm64.deb")) | .browser_download_url)
      }
  ]
  | sort_by(.run, (if .tag == "nightly" then 0 else 1 end))
  | last // empty
' <<<"$releases")"

[ -n "$pick" ] || { echo "no release with both Flow Nightly Linux .debs found" >&2; exit 1; }

version="$(jq -r .version <<<"$pick")"
date="$(jq -r .date <<<"$pick")"
url="$(jq -r .x64 <<<"$pick")"
url_arm="$(jq -r .arm64 <<<"$pick")"
echo "resolved Flow Nightly $version ($date) from tag $(jq -r .tag <<<"$pick")" >&2

# Node.js runs Flow's poToken and n-signature helpers (sidecar/*.cjs); the
# runtime has none. The newest 24.x LTS, which upstream's own Flatpak bundles
# from the SDK extension. nodejs.org publishes no size, so the sha256 from
# SHASUMS256.txt is what lets update-pins notice a re-cut archive.
node_version="$(curl -fsSL --max-time 60 https://nodejs.org/dist/index.json | jq -er '
  [.[] | select((.lts | type) == "string" and .lts != "")
       | select(.version | test("^v24\\.[0-9]+\\.[0-9]+$"))
       | select((.files | index("linux-x64")) and (.files | index("linux-arm64")))]
  | if length == 0 then error("node: no 24.x LTS release") else . end
  | sort_by(.version | ltrimstr("v") | split(".") | map(tonumber)) | last.version')"
sums="$(curl -fsSL --max-time 60 "https://nodejs.org/dist/$node_version/SHASUMS256.txt")"
node_sha() {
  local name="$1" sha
  sha="$(awk -v n="$name" '$2 == n || $2 == "*" n { print $1; c++ } END { exit c == 1 ? 0 : 1 }' <<<"$sums")" ||
    { echo "node: expected one checksum for $name" >&2; exit 1; }
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || { echo "node: invalid checksum for $name" >&2; exit 1; }
  echo "$sha"
}
node_x64="node-$node_version-linux-x64.tar.xz"
node_arm64="node-$node_version-linux-arm64.tar.xz"
node_x64_sha="$(node_sha "$node_x64")"
node_arm64_sha="$(node_sha "$node_arm64")"
echo "resolved node $node_version" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  --arg nx "https://nodejs.org/dist/$node_version/$node_x64" --arg nxs "$node_x64_sha" \
  --arg na "https://nodejs.org/dist/$node_version/$node_arm64" --arg nas "$node_arm64_sha" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"app.deb", arch:"x86_64", url:$u},
     {filename:"app.deb", arch:"aarch64", url:$ua},
     {filename:"node.tar.xz", arch:"x86_64", url:$nx, sha256:$nxs},
     {filename:"node.tar.xz", arch:"aarch64", url:$na, sha256:$nas}
   ]}'
