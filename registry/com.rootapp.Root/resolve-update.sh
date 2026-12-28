#!/usr/bin/env bash
# Update resolver for Root.
#
# Root publishes Linux builds through a Velopack feed, one per arch. The
# download page links an unversioned Root.AppImage; the feed lists each release
# as a versioned full package (a zip whose only payload is that same AppImage,
# at lib/app/Root.AppImage) with its SHA-256 and size, so the pin is taken
# without a download. Delta packages are skipped. The feed gives no release
# date, so the release is dated the day it is picked up.
# Prints JSON on stdout:
#   { "version": "0.9.164",
#     "sources": [ { "filename": "root.nupkg", "arch": "x86_64", "url": "...", "sha256": "...", "size": N }, ... ] }
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

base="https://installer.rootapp.com/installer/Linux"

fulls() { # feed directory: X64 | Arm64 -> full packages, newest first
  curl -fsSL "$base/$1/releases.linux.json" | jq -c '
    [ .Assets[] | select(.Type == "Full" and .PackageId == "Root")
                | select(.Version | test("^[0-9]+(\\.[0-9]+)+$")) ]
    | sort_by(.Version | split(".") | map(tonumber)) | reverse'
}
all_x64="$(fulls X64)"
all_arm="$(fulls Arm64)"
[ "$(jq length <<<"$all_x64")" -gt 0 ] || { echo "no full package in the x64 feed" >&2; exit 1; }

# One version for both arches: the newest one both feeds carry. The feeds do
# not move together (Dec 2026: arm64 reached 1.0.7 while x64 stayed on 1.0.0
# for weeks), so an arch running ahead must not block updates; when the other
# catches up, the next sweep picks the new common version.
v_x64="$(jq -rn --argjson x "$all_x64" --argjson a "$all_arm" \
  '[$a[].Version] as $av | first($x[] | select(.Version as $v | $av | index($v))) | .Version // empty')"
[ -n "$v_x64" ] || { echo "the x64 and arm64 feeds share no version" >&2; exit 1; }
v_arm_latest="$(jq -r '.[0].Version // empty' <<<"$all_arm")"
v_x64_latest="$(jq -r '.[0].Version' <<<"$all_x64")"
[ "$v_x64_latest" = "$v_arm_latest" ] \
  || echo "feeds disagree (x64 $v_x64_latest, arm64 ${v_arm_latest:-nothing}); using $v_x64" >&2
x64="$(jq -c --arg v "$v_x64" 'first(.[] | select(.Version == $v))' <<<"$all_x64")"
arm="$(jq -c --arg v "$v_x64" 'first(.[] | select(.Version == $v))' <<<"$all_arm")"

src() { # feed directory, asset JSON, flatpak arch
  jq -c --arg b "$base/$1" --arg a "$3" '{
      filename: "root.nupkg", arch: $a,
      url: ($b + "/" + .FileName),
      sha256: (.SHA256 | ascii_downcase), size: .Size }' <<<"$2"
}
sx64="$(src X64 "$x64" x86_64)"
sarm="$(src Arm64 "$arm" aarch64)"
for s in "$sx64" "$sarm"; do
  jq -e '.url | test("/Root-[0-9.]+-linux-full\\.nupkg$")' <<<"$s" >/dev/null \
    || { echo "unexpected package name: $s" >&2; exit 1; }
done

echo "resolved Root $v_x64" >&2
jq -n --arg v "$v_x64" --argjson a "$sx64" --argjson b "$sarm" \
  '{version:$v, sources:[$a, $b]}'
