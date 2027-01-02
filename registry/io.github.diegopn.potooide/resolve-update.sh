#!/usr/bin/env bash
set -euo pipefail

headers=()
if [[ -n ${GITHUB_TOKEN:-} ]]; then
  headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
release=$(curl -fsSL "${headers[@]}" https://api.github.com/repos/diegopn/potoo-ide/releases/latest)
jq -e '
  . as $r |
  if $r.draft != false or $r.prerelease != false or
     ($r.tag_name | type != "string" or (test("^v[0-9]+\\.[0-9]+\\.[0-9]+$") | not)) or
     ($r.published_at | type != "string" or (test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T") | not)) or
     ($r.assets | type != "array")
  then error("missing or invalid stable release metadata") else . end |
  ($r.tag_name | ltrimstr("v")) as $version |
  def asset($arch):
    ("Potoo-IDE-" + $version + "-linux-" + $arch + ".deb") as $name |
    [$r.assets[] | select(.name == $name)] |
    if length != 1 then error("expected exactly one " + $name)
    elif (.[0].size | type != "number" or . <= 0) or
         (.[0].digest | type != "string" or (test("^sha256:[0-9a-f]{64}$") | not)) or
         .[0].browser_download_url != ("https://github.com/diegopn/potoo-ide/releases/download/" + $r.tag_name + "/" + $name)
    then error("missing or invalid metadata for " + $name)
    else .[0].browser_download_url end;
  {version: $version, releaseDate: ($r.published_at | split("T")[0]),
   sources: [
     {filename: "potoo-ide.deb", arch: "x86_64", url: asset("x86_64")},
     {filename: "potoo-ide.deb", arch: "aarch64", url: asset("aarch64")}
   ]}
' <<< "$release"
