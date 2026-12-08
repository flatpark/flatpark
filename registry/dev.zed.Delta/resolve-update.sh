#!/usr/bin/env bash
set -euo pipefail
api='https://delta.dev/api/releases/stable/latest/asset?asset=delta&os=linux&arch='
x86=$(curl -fsSL "${api}x86_64")
arm=$(curl -fsSL "${api}aarch64")
jq -en --argjson x "$x86" --argjson a "$arm" '
  if ($x.version | type) != "string" or ($x.version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$") | not) or $x.version != $a.version then error("invalid or mismatched release versions")
  elif $x.url != ("https://releases.delta.dev/releases/stable/" + $x.version + "/delta-linux-x86_64.tar.gz") or $a.url != ("https://releases.delta.dev/releases/stable/" + $a.version + "/delta-linux-aarch64.tar.gz") then error("unexpected release URLs")
  else {version: $x.version, sources: [{filename:"delta.tar.gz", arch:"x86_64", url:$x.url}, {filename:"delta.tar.gz", arch:"aarch64", url:$a.url}]} end'
