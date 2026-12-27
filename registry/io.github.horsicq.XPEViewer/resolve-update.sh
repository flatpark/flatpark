#!/usr/bin/env bash
# Update resolver for XPEViewer.
#
# Prints the current version + the official Linux AppImage and the same
# release's Debian package as JSON on stdout:
#   { "version": "0.05", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "xpeviewer.AppImage", "arch": "x86_64", "url": "..." },
#                  { "filename": "xpeviewer.deb", "arch": "x86_64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting; FlatPark downloads the
# URLs and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# Upstream publishes versioned GitHub releases, but the newest tag (0.06)
# ships no Linux build at all; the newest release that carries the
# AppImage is 0.05. Upstream also keeps a rolling "Beta" release: its tag is
# not a version, and it collects CI builds of several versions (Ubuntu .debs,
# Windows zips) with no AppImage, so it is skipped by name; drafts too.
# The API's list order is not a contract, so releases are sorted by
# published_at, newest first, before the walk. This takes
# the first release that has BOTH the x86_64 AppImage and the Debian 12
# .deb, rather than trusting `releases/latest`. The .deb contributes only
# the interface translations the AppImage build omits (see apply_extra.sh);
# its binary is never used. A release missing either asset is skipped; if
# none matches, the resolver fails loudly instead of pinning a stale URL.
# Asset names are matched exactly so the macOS/Windows/other-distro
# variants can never be picked by accident.
set -euo pipefail

repo="horsicq/XPEViewer"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rels="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=20")"

version=""; date=""; url=""; deb=""
while IFS=$'\t' read -r tag published; do
  [ -n "$tag" ] || continue
  case "$tag" in
    Beta) continue ;;
  esac
  found="$(jq -r --arg v "$tag" '[.[] | select(.tag_name == $v)
      | .assets[] | select(.name == "XPEViewer-\($v)-x86_64.AppImage")
      | .browser_download_url] | if length == 1 then .[0] else empty end' <<<"$rels")"
  found_deb="$(jq -r --arg v "$tag" '[.[] | select(.tag_name == $v)
      | .assets[] | select(.name == "xpeviewer_\($v)_Debian_12_amd64.deb")
      | .browser_download_url] | if length == 1 then .[0] else empty end' <<<"$rels")"
  if [ -n "$found" ] && [ -n "$found_deb" ]; then
    version="$tag"; date="${published:0:10}"; url="$found"; deb="$found_deb"; break
  fi
  echo "release $tag lacks the AppImage and/or Debian .deb, skipping" >&2
done < <(jq -r '[.[] | select((.draft | not) and .published_at != null)]
    | sort_by(.published_at) | reverse
    | .[] | "\(.tag_name)\t\(.published_at)"' <<<"$rels")

[ -n "$version" ] && [ -n "$url" ] && [ -n "$deb" ] && [ -n "$date" ] || {
  echo "failed to resolve XPEViewer release with a Linux AppImage and .deb" >&2
  exit 1
}
for u in "$url" "$deb"; do
  case "$u" in
    https://github.com/horsicq/XPEViewer/releases/download/*) ;;
    *) echo "refusing a download URL outside XPEViewer's release host: $u" >&2; exit 1 ;;
  esac
  # GitHub release downloads answer a redirect to the object store, so follow
  # it with a one-byte range request instead of a bare HEAD (302 without -L).
  code="$(curl -fsSL -r 0-0 "$u" -o /dev/null -w '%{http_code}' || true)"
  case "$code" in 200 | 206) ;; *) echo "XPEViewer names $version but $u answers $code" >&2; exit 1 ;; esac
done

echo "resolved XPEViewer $version ($date): $url | $deb" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ud "$deb" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"xpeviewer.AppImage", arch:"x86_64", url:$u},
     {filename:"xpeviewer.deb", arch:"x86_64", url:$ud}
   ]}'
