#!/usr/bin/env bash
set -euo pipefail

repo="Chipi-Chapa-Corp/sele"
headers=()
if [ -n "${GITHUB_TOKEN:-}" ]; then
    headers=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi
releases="$(curl -fsSL --retry 3 "${headers[@]}" "https://api.github.com/repos/$repo/releases?per_page=30")"

# Since 4.3.0 upstream publishes per-platform releases (v4.3.0-linux-x64) and
# only sometimes a combined vX.Y.Z one (4.3.0 has none), so take the highest
# version among stable releases of either kind that carry the Linux tarball;
# on a tie prefer the combined tag. Require one official Linux x64 tarball;
# never fall back to the Flatpak bundle, a prerelease, or an Actions artifact.
jq -e '
    [.[] | select(.draft | not) | select(.prerelease | not)
        | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+(-linux-x64)?$"))
        | . as $r
        | [.assets[] | select(.name == "sele-linux-x64.tar.gz") | .browser_download_url] as $urls
        | select(($urls | length) == 1)
        | ($r.tag_name | ltrimstr("v") | sub("-linux-x64$"; "")) as $version
        | {version: $version,
           key: (($version | split(".") | map(tonumber)) + [if ($r.tag_name | endswith("-linux-x64")) then 0 else 1 end]),
           releaseDate: ($r.published_at | split("T")[0]),
           url: $urls[0]}]
    | if length == 0 then error("no stable Sele release with exactly one sele-linux-x64.tar.gz asset")
      else max_by(.key) | {version, releaseDate,
           sources: [{filename: "sele.tar.gz", arch: "x86_64", url}]} end
' <<<"$releases"
