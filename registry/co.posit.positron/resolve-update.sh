#!/bin/bash
set -euo pipefail

# Posit's index includes development aliases. Select the newest stable release
# and report the archive size so FlatPark can detect a change independently.
r_version="$(curl -fsSL --max-time 60 https://cdn.posit.co/r/versions.json |
  jq -er '
    [.r_versions[] | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))]
    | max_by(split(".") | map(tonumber))
    // error("no stable Portable R version in Posit index")')"
r_url_x86="https://cdn.posit.co/r/manylinux_2_34/R-${r_version}-manylinux_2_34.tar.gz"
r_url_arm="https://cdn.posit.co/r/manylinux_2_34/R-${r_version}-manylinux_2_34-arm64.tar.gz"
r_size_x86="$(curl -fsSLI --max-time 60 -o /dev/null -w '%header{content-length}' "$r_url_x86")"
r_size_arm="$(curl -fsSLI --max-time 60 -o /dev/null -w '%header{content-length}' "$r_url_arm")"
if [[ ! "$r_size_x86" =~ ^[1-9][0-9]*$ ]] || [[ ! "$r_size_arm" =~ ^[1-9][0-9]*$ ]]; then
  echo "missing or invalid Content-Length for Portable R ($r_version)" >&2
  exit 1
fi

curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/posit-dev/positron/releases/latest |
  jq -ce \
    --arg r_url_x86 "$r_url_x86" --argjson r_size_x86 "$r_size_x86" \
    --arg r_url_arm "$r_url_arm" --argjson r_size_arm "$r_size_arm" '
    .tag_name as $version |
    if .draft or .prerelease or ($version | test("^[0-9]+\\.[0-9]+\\.[0-9]+-[0-9]+$") | not)
    then error("unexpected Positron release")
    else
      "https://cdn.posit.co/positron/releases/deb/x86_64/Positron-\($version)-x64.deb" as $url_x86 |
      "https://cdn.posit.co/positron/releases/deb/arm64/Positron-\($version)-arm64.deb" as $url_arm |
      if (.body | contains("(" + $url_x86 + ")") | not) or (.body | contains("(" + $url_arm + ")") | not)
      then error("Positron x64 or arm64 Debian download is missing")
      else {
        version: $version,
        releaseDate: .published_at[0:10],
        releaseUrl: .html_url,
        sources: [
          {filename: "positron.deb", arch: "x86_64", url: $url_x86},
          {filename: "portable-r.tar.gz", arch: "x86_64", url: $r_url_x86, size: $r_size_x86},
          {filename: "positron.deb", arch: "aarch64", url: $url_arm},
          {filename: "portable-r.tar.gz", arch: "aarch64", url: $r_url_arm, size: $r_size_arm}
        ]
      } end
    end'
