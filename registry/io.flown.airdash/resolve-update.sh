#!/bin/sh
set -eu

# Read the publisher's stable Snap Store channel, independently of GitHub tags.
response=$(curl -fsSL --retry 3 -H 'Snap-Device-Series: 16' \
    https://api.snapcraft.io/v2/snaps/info/airdash)

printf '%s\n' "$response" | jq -e '
  [."channel-map"[] | select(.channel.track == "latest" and .channel.risk == "stable" and .channel.architecture == "amd64")]
  | if length != 1 then error("Expected one amd64 stable AirDash Snap") else .[0] end
  | {
      version: .version,
      releaseDate: (.channel."released-at"[:10]),
      releaseUrl: "https://snapcraft.io/airdash",
      sources: [{filename: "airdash.snap", url: .download.url, size: .download.size}]
    }
'
