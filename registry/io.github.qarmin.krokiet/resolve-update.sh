#!/usr/bin/env bash
set -euo pipefail

repo=qarmin/czkawka
headers=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
release="$(curl -fsSL --connect-timeout 15 --max-time 120 "${headers[@]}" \
  "https://api.github.com/repos/$repo/releases/latest")"

jq -e --arg repo "$repo" '
  . as $r |
  if (.draft == false and .prerelease == false
      and (.tag_name | type == "string" and test("^v?[0-9]+\\.[0-9]+\\.[0-9]+$"))
      and (.published_at | type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")))
  then . else error("invalid stable release metadata") end |
  [
    {name:"linux_krokiet_x86_64", arch:"x86_64"},
    {name:"linux_krokiet_arm64", arch:"aarch64"}
  ] as $expected |
  [
    $expected[] as $e |
    ([$r.assets[] | select(.name == $e.name)]) as $matches |
    if ($matches | length) == 1 then $matches[0]
    else error("missing or duplicate Linux asset: " + $e.name) end |
    if (.state == "uploaded" and .size > 0
        and (.digest | type == "string" and test("^sha256:[0-9a-f]{64}$"))
        and .browser_download_url == ("https://github.com/" + $repo + "/releases/download/" + $r.tag_name + "/" + $e.name))
    then {
      filename:$e.name,
      arch:$e.arch,
      url:.browser_download_url,
      sha256:(.digest | sub("^sha256:"; "")),
      size:.size
    }
    else error("invalid Linux asset metadata: " + $e.name) end
  ] |
  {
    version:($r.tag_name | ltrimstr("v")),
    releaseDate:($r.published_at[0:10]),
    releaseUrl:$r.html_url,
    sources:.
  }
' <<<"$release"
