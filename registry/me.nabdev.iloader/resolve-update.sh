#!/usr/bin/env bash
set -euo pipefail
# Upstream does not always mark its newest release as "latest" (v2.4.4 was
# published without it, so /releases/latest stayed on v2.4.3): read the list
# and take the highest stable vX.Y.Z tag that carries both Debian assets.
rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} 'https://api.github.com/repos/nab138/iloader/releases?per_page=30')"
# Require exactly one official Debian asset for each supported architecture.
jq -e '
  def asset($name; $arch):
    [.assets[] | select(.name == $name)] |
    if length != 1 then error("expected one " + $name) else
      .[0] | {filename:"iloader.deb", arch:$arch, url:.browser_download_url, size:.size}
    end;
  [.[] | select(.draft == false and .prerelease == false)
       | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))
       | select(any(.assets[]; .name == "iloader-linux-amd64.deb"))
       | select(any(.assets[]; .name == "iloader-linux-arm64.deb"))]
  | sort_by(.tag_name | ltrimstr("v") | split(".") | map(tonumber)) | last
  | if . == null then error("no stable release with both Debian assets") else . end
  | {version:(.tag_name | ltrimstr("v")), releaseDate:(.published_at[0:10]),
     releaseUrl:.html_url,
     sources:[asset("iloader-linux-amd64.deb"; "x86_64"), asset("iloader-linux-arm64.deb"; "aarch64")]}
' <<<"$rels"
