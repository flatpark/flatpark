#!/usr/bin/env bash
# Update resolver for OmniGet. Prints OmniGet's .deb first, then the two helper
# tools the package bundles, each released on its own: the yt-dlp onedir build
# and Deno, the JavaScript runtime yt-dlp uses for YouTube. update-pins.mjs
# re-pins the helpers when only they move, without adding a <release>.
set -euo pipefail
api() {
  curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/$1/releases/latest"
}
release="$(api tonhowtf/omniget)"
ytdlp="$(api yt-dlp/yt-dlp)"
deno="$(api denoland/deno)"
jq -e --argjson ytdlp "$ytdlp" --argjson deno "$deno" '
  def asset($name):
    [.assets[] | select(.name == $name)]
    | if length == 1 then .[0] else error("expected exactly one " + $name) end;
  def stable($tagre):
    if .draft != false or .prerelease != false then error(.html_url + ": draft or prerelease")
    elif (.tag_name | test($tagre) | not) then error("unexpected tag " + .tag_name)
    else . end;
  (stable("^v[0-9]+\\.[0-9]+\\.[0-9]+$") | .tag_name | ltrimstr("v")) as $v
  | asset("omniget_\($v)_amd64.deb") as $app
  | ($ytdlp | stable("^[0-9]{4}\\.[0-9]{2}\\.[0-9]{2}(\\.[0-9]+)?$") | asset("yt-dlp_linux.zip")) as $y
  | ($deno | stable("^v[0-9]+(\\.[0-9]+)*$") | asset("deno-x86_64-unknown-linux-gnu.zip")) as $d
  | {version: $v, releaseDate: .published_at[0:10], releaseUrl: .html_url,
     sources: [{filename: "omniget.deb", arch: "x86_64", url: $app.browser_download_url},
               {filename: "yt-dlp.zip", arch: "x86_64", url: $y.browser_download_url},
               {filename: "deno.zip", arch: "x86_64", url: $d.browser_download_url}]}
' <<<"$release"
