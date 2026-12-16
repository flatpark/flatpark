#!/usr/bin/env bash
set -euo pipefail
release="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} https://api.github.com/repos/subhra74/xdm/releases/latest)"
jq -e '
  def asset($name): [.assets[] | select(.name == $name)] | if length == 1 then .[0].browser_download_url else error("expected one " + $name) end;
  if .draft != false or .prerelease != false or (.tag_name | test("^[0-9]+(\\.[0-9]+)+$") | not) then error("unexpected release") else . end
  | .tag_name as $v
  | {version: $v, releaseDate: .published_at[0:10], sources: [
      {filename: "xdm.tar.gz", arch: "x86_64", url: asset("xdm-app-" + $v + "-linux-x64.tar.gz")},
      {filename: "xdm.tar.gz", arch: "aarch64", url: asset("xdm-app-" + $v + "-linux-arm64.tar.gz")} ]}
' <<<"$release"
