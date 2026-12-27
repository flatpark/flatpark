#!/usr/bin/env bash
# Resolve the latest stable Linux x86_64 release tarball for Instally.
set -euo pipefail

for cmd in curl jq; do
  command -v "$cmd" >/dev/null || { echo "missing command: $cmd" >&2; exit 1; }
done

repo="gabors0/instally"
headers=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

rel="$(curl -fsSL --connect-timeout 15 --max-time 120 "${headers[@]}" \
  "https://api.github.com/repos/$repo/releases/latest")"

jq -e --arg repo "$repo" '
  . as $r |
  if (.draft == false and .prerelease == false
      and (.tag_name | type == "string")
      and (.tag_name | test("^v?[0-9]+\\.[0-9]+(\\.[0-9]+)?$"))
      and (.published_at | type == "string")
      and (.published_at | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")))
  then . else error("invalid stable release metadata") end |
  ("instally-" + $r.tag_name + "-linux-x86_64.tar.gz") as $asset_name |
  [$r.assets[] | select(.name == $asset_name)] |
  if length == 1 then .[0] else error("missing or duplicate asset: " + $asset_name) end |
  if (.size > 0 and .state == "uploaded" and
      .browser_download_url == ("https://github.com/" + $repo + "/releases/download/" + $r.tag_name + "/" + $asset_name))
  then
    {
      version: ($r.tag_name | ltrimstr("v")),
      releaseDate: $r.published_at[0:10],
      releaseUrl: $r.html_url,
      sources: [
        {filename: "instally-linux-x86_64.tar.gz", arch: "x86_64", url: .browser_download_url}
      ]
    }
  else error("invalid asset: " + $asset_name) end
' <<<"$rel"
