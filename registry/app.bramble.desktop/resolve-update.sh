#!/usr/bin/env bash
# Update resolver for Bramble. Prints the newest desktop release as JSON.
#
# bramble-sh/bramble releases every client from one repository, tagged
# <version>-android, -chromium, -firefox, -cli and -desktop, so releases/latest
# is usually another client. Only <x.y.z>-desktop tags are this package; the
# newest by publication date is taken, and a missing .deb is an error.
set -euo pipefail

repo="bramble-sh/bramble"

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100" |
  jq '[.[] | select((.draft or .prerelease) | not)
           | select(.tag_name | test("^[0-9]+(\\.[0-9]+)+-desktop$"))]
      | max_by(.published_at) // empty')"
[ -n "$rel" ] || { echo "no desktop release found" >&2; exit 1; }

jq -e '
  (.tag_name | rtrimstr("-desktop")) as $v
  | def deb($arch): [.assets[] | select(.name == "Bramble_\($v)_\($arch).deb")
      | .browser_download_url][0] // error("no \($arch) .deb in \($v)");
  { version: $v,
    releaseDate: .published_at[0:10],
    releaseUrl: .html_url,
    sources: [
      { filename: "bramble.deb", arch: "x86_64", url: deb("amd64") },
      { filename: "bramble.deb", arch: "aarch64", url: deb("arm64") } ] }' <<<"$rel"
