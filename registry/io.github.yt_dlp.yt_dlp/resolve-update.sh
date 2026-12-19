#!/usr/bin/env bash
# Update resolver for yt-dlp. Prints the yt-dlp release first, then Deno, the
# JavaScript runtime it bundles, which is released on its own: update-pins.mjs
# re-pins Deno when it moves without adding a <release> to the metainfo.
set -euo pipefail
release="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest)"
# Deno: the newest stable release's glibc builds for both arches.
deno="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/denoland/deno/releases/latest)"
# Match only the official glibc onedir builds, whose self-updater is disabled.
jq -e --argjson deno "$deno" '
  def asset($name):
    [.assets[] | select(.name == $name)]
    | if length == 1 then .[0] else error("expected exactly one " + $name) end;
  def stable:
    if .draft != false or .prerelease != false then error(.html_url + ": draft or prerelease")
    elif (.tag_name | test("^v[0-9]+(\\.[0-9]+)*$") | not) then error("deno: unexpected tag " + .tag_name)
    else . end;
  def deno($name):
    ($deno | stable | .tag_name) as $t | ($deno | asset($name)).browser_download_url
    | if . == "https://github.com/denoland/deno/releases/download/\($t)/\($name)" then .
      else error("deno: unexpected asset URL " + .) end;
  . as $r | ($r | asset("yt-dlp_linux.zip")) as $x
  | ($r | asset("yt-dlp_linux_aarch64.zip")) as $a
  | {version: .tag_name, releaseDate: .published_at[0:10],
     sources: [{filename: "yt-dlp.zip", arch: "x86_64", url: $x.browser_download_url},
               {filename: "yt-dlp.zip", arch: "aarch64", url: $a.browser_download_url},
               {filename: "deno.zip", arch: "x86_64", url: deno("deno-x86_64-unknown-linux-gnu.zip")},
               {filename: "deno.zip", arch: "aarch64", url: deno("deno-aarch64-unknown-linux-gnu.zip")}]}
' <<<"$release"
