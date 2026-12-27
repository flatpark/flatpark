#!/usr/bin/env bash
# Update resolver for Visual Studio Code.
#
# Microsoft's update service reports the latest stable build per platform,
# with a versioned, commit-addressed .deb URL:
#   https://update.code.visualstudio.com/api/update/linux-deb-x64/stable/latest
#
# Prints the version + both .deb URLs as JSON on stdout, then host-spawn for
# both arches: a second download with releases of its own, which
# update-pins.mjs re-pins when it moves without adding a <release>. Logs go to
# stderr.
# No hashing, no manifest rewriting — FlatPark downloads the URLs and computes
# the extra-data sha256/size at build time.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

api="https://update.code.visualstudio.com/api/update"

x64="$(curl -fsSL --max-time 60 "$api/linux-deb-x64/stable/latest")"
arm64="$(curl -fsSL --max-time 60 "$api/linux-deb-arm64/stable/latest")"

version="$(jq -r '.productVersion' <<<"$x64")"
version_arm64="$(jq -r '.productVersion' <<<"$arm64")"
url_amd64="$(jq -r '.url' <<<"$x64")"
url_arm64="$(jq -r '.url' <<<"$arm64")"
date="$(jq -r '.timestamp / 1000 | floor | strftime("%Y-%m-%d")' <<<"$x64")"

[ -n "$version" ] && [ "$version" != null ] || { echo "failed to resolve the VS Code release" >&2; exit 1; }
[ "$version" = "$version_arm64" ] || {
  echo "x64 and arm64 disagree: x64=$version arm64=$version_arm64" >&2
  exit 1
}
[[ "$url_amd64" == *"/code_${version}-"*"_amd64.deb" ]] || { echo "unexpected x64 URL: $url_amd64" >&2; exit 1; }
[[ "$url_arm64" == *"/code_${version}-"*"_arm64.deb" ]] || { echo "unexpected arm64 URL: $url_arm64" >&2; exit 1; }

echo "resolved VS Code $version ($date)" >&2

# host-spawn: the newest stable release's static binaries.
host_spawn="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/1player/host-spawn/releases/latest | jq -ce '
  def asset($name):
    .tag_name as $t | [.assets[] | select(.name == $name)]
    | if length != 1 then error("host-spawn: expected one " + $name)
      elif .[0].browser_download_url != "https://github.com/1player/host-spawn/releases/download/\($t)/\($name)" then error("host-spawn: unexpected asset URL")
      else .[0].browser_download_url end;
  if .draft != false or .prerelease != false then error("host-spawn: latest release is a draft or prerelease")
  elif (.tag_name | test("^v[0-9]+(\\.[0-9]+)*$") | not) then error("host-spawn: unexpected tag " + .tag_name)
  else [{filename: "host-spawn", arch: "x86_64", url: asset("host-spawn-x86_64")},
        {filename: "host-spawn", arch: "aarch64", url: asset("host-spawn-aarch64")}] end')"
echo "resolved host-spawn $(jq -r '.[0].url' <<<"$host_spawn")" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_amd64" --arg ua "$url_arm64" --argjson hs "$host_spawn" \
  '{version:$v, releaseDate:$d, releaseUrl:"https://code.visualstudio.com/updates", sources:([
     {filename:"code.deb", arch:"x86_64",  url:$u},
     {filename:"code.deb", arch:"aarch64", url:$ua}
   ] + $hs)}'
