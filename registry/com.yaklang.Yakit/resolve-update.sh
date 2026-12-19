#!/usr/bin/env bash
# Update resolver for Yakit.
#
# Prints the latest Yakit version, release date and the official Linux x86_64
# and arm64 AppImages as JSON on stdout; logs go to stderr. Hashing and manifest
# rewriting are handled by FlatPark's update automation.
#
# yaklang/yakit publishes several products from one repository: Yakit itself
# (tags v<x.y.z>-<MMDD>, e.g. v1.4.9-1212), and other products whose tags carry
# a suffix (v1.1.2-1211-memfit, v1.2.4-1120-irify, v2.10.30-render, ...).
# releases/latest can therefore point at another product, so this walks the
# release list, keeps only Yakit tags with both Linux AppImages, and picks the
# newest by published_at (not list position). The other products are skipped
# on purpose; update.stale_ignore in flatpark.yml says the same.
set -euo pipefail

repo="yaklang/yakit"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

rels="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=50")"

out="$(jq -e '
  def asset($name):
    [.assets[] | select(.name == $name)]
    | if length == 1 then .[0].browser_download_url else empty end;
  [ .[]
    | select(.draft == false and .prerelease == false)
    | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+-[0-9]{4}$"))
    | (.tag_name | ltrimstr("v")) as $v
    | { version: $v,
        published: .published_at,
        x86: asset("Yakit-\($v)-linux-amd64.AppImage"),
        arm: asset("Yakit-\($v)-linux-arm64.AppImage") }
    | select(.x86 != null and .arm != null) ]
  | sort_by(.published) | last
  | if . == null then error("no Yakit release with both Linux AppImages") else . end
  | { version, releaseDate: .published[0:10],
      sources: [ {filename: "yakit.AppImage", arch: "x86_64", url: .x86},
                 {filename: "yakit.AppImage", arch: "aarch64", url: .arm} ] }
' <<<"$rels")" || { echo "failed to resolve Yakit release" >&2; exit 1; }

echo "resolved Yakit $(jq -r .version <<<"$out") ($(jq -r .releaseDate <<<"$out"))" >&2
printf '%s\n' "$out"
