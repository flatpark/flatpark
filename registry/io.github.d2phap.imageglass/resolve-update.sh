#!/usr/bin/env bash
# Update resolver for ImageGlass.
#
# Prints the newest stable ImageGlass release that ships the portable Linux
# tarball, as JSON on stdout; logs go to stderr.
#
# The repository publishes two product lines: ImageGlass 10 (Windows, macOS
# and Linux) and maintenance releases of ImageGlass 9, which are Windows-only
# (9.6.1.807 came out after 10.0.0). releases/latest can therefore land on a
# release with no Linux asset, so this walks the list, keeps releases carrying
# the Linux tarball, and takes the newest by published_at rather than by list
# position.
#
# Stable releases only, with one bounded exception: while upstream's newest
# stable release is 10.0.x, 10.1 prereleases are taken too. ImageGlass 10.0.x
# shows its first window only once the desktop's settings portal reports a
# dark colour scheme or an accent colour, so on desktops that report neither
# (Hyprland, Sway and other wlroots sessions, among others) it starts with no
# window; 10.1 opens it after a short wait either way. Once a 10.1 stable
# release is out the exception no longer matches and this is stable-only
# again; delete it then.
set -euo pipefail

repo="d2phap/ImageGlass"

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
         "https://api.github.com/repos/$repo/releases?per_page=30")"

pick="$(jq -c '
  [ .[]
    | select(.draft | not)
    | . as $r
    | ($r.assets[] | select(.name | test("^ImageGlass_[0-9][0-9.]*(-(beta|rc))?_linux-x64\\.tar\\.gz$"))) as $a
    | { version: ($r.tag_name | ltrimstr("v")),
        prerelease: $r.prerelease,
        published: $r.published_at,
        url: $a.browser_download_url,
        releaseUrl: $r.html_url } ]
  | ([ .[] | select(.prerelease | not) ] | sort_by(.published) | last) as $stable
  | if $stable == null then empty
    elif ($stable.version | startswith("10.0.")) then
      [ .[] | select((.prerelease | not) or (.version | startswith("10.1."))) ]
      | sort_by(.published) | last
    else $stable end
  | del(.prerelease)' <<<"$rels")"

[ -n "$pick" ] || { echo "no stable ImageGlass release with a linux-x64 tarball" >&2; exit 1; }

version="$(jq -r '.version' <<<"$pick")"
date="$(jq -r '.published' <<<"$pick" | cut -c1-10)"
url="$(jq -r '.url' <<<"$pick")"
release_url="$(jq -r '.releaseUrl' <<<"$pick")"
echo "resolved ImageGlass $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg r "$release_url" \
  '{version:$v, releaseDate:$d, releaseUrl:$r,
    sources:[{filename:"imageglass.tar.gz", arch:"x86_64", url:$u}]}'
