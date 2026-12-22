#!/usr/bin/env bash
set -euo pipefail

# Follow stable releases on the 0.11 Python line.
release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  'https://api.github.com/repos/freedomofpress/dangerzone/releases?per_page=100' |
  jq -e '
    map(select(.draft == false and .prerelease == false) |
        .version = (.tag_name | ltrimstr("v")) |
        select(.version | test("^0[.]11[.][0-9]+$"))) |
    max_by(.version | split(".") | map(tonumber)) // error("no stable Dangerzone 0.11 release")
  ')"
version="$(jq -r '.version' <<< "$release")"
repo=https://packages.freedom.press/apt-tools-prod
url="$repo/pool/main/d/dangerzone/dangerzone_${version}_amd64.deb"
curl -fsSIL "$url" >/dev/null

wheel_source() {
  local project="$1" line="$2" stem="${1//-/_}"
  curl -fsSL -H 'Accept: application/vnd.pypi.simple.v1+json' "https://pypi.org/simple/$project/" |
    jq -ce --arg stem "$stem" --arg line "$line" '
      [.files[] | select(.yanked == false) |
       .version = (.filename | capture("^" + $stem + "-(?<version>[0-9]+[.][0-9]+([.][0-9]+)?)-py3-none-any[.]whl$").version) |
       select(.version | startswith($line))] |
      max_by(.version | split(".") | map(tonumber)) |
      if . == null then error("no stable " + $stem + " wheel for " + $line)
      else {filename: ($stem + ".whl"), arch: "x86_64", url, sha256: .hashes.sha256, size}
      end
    '
}

wheels="$(
  wheel_source click 8. &&
  wheel_source platformdirs 4. &&
  wheel_source requests 2. &&
  wheel_source urllib3 2. &&
  wheel_source idna 3. &&
  wheel_source charset-normalizer 3. &&
  wheel_source certifi ""
)"
jq -s --arg url "$url" --argjson release "$release" '{
  version: $release.version,
  releaseDate: ($release.published_at | split("T")[0]),
  releaseUrl: $release.html_url,
  sources: [{filename: "dangerzone.deb", arch: "x86_64", url: $url}] + .
}' <<< "$wheels"
