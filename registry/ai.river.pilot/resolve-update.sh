#!/usr/bin/env bash
# Update resolver for River Pilot.
#
# Prints the current version and the two Linux .deb downloads as JSON on
# stdout, logs on stderr. Stable desktop releases are tagged
# river-pilot/<date>-<sha> with River-Pilot-linux-x86_64.deb and
# River-Pilot-linux-aarch64.deb; the same repository also publishes the Android
# app (river-pilot-android/*) and rolling prerelease builds
# (river-pilot/main-*), so releases/latest is not reliable. Walk the release
# list, require both .deb assets on a non-draft, non-prerelease release of the
# river-pilot/ channel, and pick the newest by published_at (the API orders
# releases by tag creation, not publication).
set -euo pipefail

repo="riverai-org/river-pilot"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

releases="$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=100")"

resolved="$(jq -e '
  [ .[]
    | select(.draft == false and .prerelease == false)
    | select(.tag_name | startswith("river-pilot/"))
    | select([.assets[].name] | index("River-Pilot-linux-x86_64.deb") != null)
    | select([.assets[].name] | index("River-Pilot-linux-aarch64.deb") != null)
  ]
  | sort_by(.published_at) | last
  | (.tag_name | ltrimstr("river-pilot/")) as $v
  | {
      version: $v,
      releaseDate: (.published_at | split("T")[0]),
      releaseUrl: .html_url,
      sources: [
        {filename: "river-pilot.deb", arch: "x86_64",
         url: ([.assets[] | select(.name == "River-Pilot-linux-x86_64.deb") | .browser_download_url][0])},
        {filename: "river-pilot.deb", arch: "aarch64",
         url: ([.assets[] | select(.name == "River-Pilot-linux-aarch64.deb") | .browser_download_url][0])}
      ]
    }
  | if (.sources | all(.url != null)) then . else error("newest river-pilot release is missing a Linux .deb") end
' <<<"$releases")"

echo "resolved river-pilot $(jq -r .version <<<"$resolved") ($(jq -r .releaseDate <<<"$resolved"))" >&2
printf '%s\n' "$resolved"
