#!/usr/bin/env bash
set -euo pipefail
repo=m-obeid/Mixtapes
# All app releases are prereleases; /latest excludes them. Ignore dependency tags.
releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases?per_page=100")"

# Upstream's tarball is built on whatever host cut the release. From 2026-10-31.2
# that host has OpenSSL 4, so the binary links libssl.so.4, which org.gnome.Platform
# (OpenSSL 3) doesn't have: the app dies at startup with "error while loading shared
# libraries: libssl.so.4". Take the newest release whose binary still links OpenSSL 3,
# until FlatPark has an OpenSSL 4 stack (flatpark/prebuilt) to pin beside it.
needs_openssl4() {
  # grep -c reads to the end, so no stage of the pipe dies of SIGPIPE under pipefail.
  local hits
  hits="$(curl -fsSL "$1" | zstd -dc | tar -xOf - usr/bin/mixtapes | grep -acF 'libssl.so.4')" || [ "${hits:-0}" = 0 ]
  [ "${hits:-0}" -gt 0 ]
}

while read -r release; do
  version="$(jq -er '.tag_name' <<<"$release")"
  asset="mixtapes-$version-x86_64.tar.zst"
  url="$(jq -er --arg name "$asset" '[.assets[] | select(.name == $name)] | if length == 1 then .[0].browser_download_url else error("expected one x86_64 Linux tarball") end' <<<"$release")"
  [[ "$url" == "https://github.com/$repo/releases/download/$version/$asset" ]] || { echo "unexpected artifact URL: $url" >&2; exit 1; }
  if needs_openssl4 "$url"; then
    echo "skipping $version: binary links libssl.so.4, which the GNOME runtime lacks" >&2
    continue
  fi
  date="$(jq -er '.published_at | split("T")[0]' <<<"$release")"
  jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
    '{version:$v, releaseDate:$d, sources:[{filename:"mixtapes.tar.zst", url:$u}]}'
  exit 0
done < <(jq -c '[.[] | select(.draft == false) | select(.tag_name | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}\\.[0-9]+$"))] | sort_by(.published_at) | reverse | .[]' <<<"$releases")
echo "no Mixtapes release links OpenSSL 3" >&2
exit 1
