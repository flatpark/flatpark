#!/usr/bin/env bash
# Update resolver for ILSpy.
#
# Prints the current version + both official Linux builds as JSON on stdout:
#   { "version": "11.3", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "ilspy.zip", "arch": "x86_64", "url": "..." },
#                  { "filename": "ilspy.zip", "arch": "aarch64", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting; FlatPark downloads the
# URLs and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
#
# Upstream publishes versioned GitHub releases; the tag is the version with a
# leading "v" and published_at supplies the date. Each release ships
# ILSpy_linux-x64_<full-version>.zip and ILSpy_linux-arm64_<full-version>.zip
# alongside Windows/macOS builds. The full version (with build number) is
# only known from the asset names, so both are matched against the release's
# own asset list and exactly one match per arch is required - an ambiguous
# or missing match fails loudly instead of pinning a stale URL. The Inter
# fonts archive is a fixed download held outside the managed block and is
# not resolved here.
set -euo pipefail

repo="icsharpcode/ILSpy"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"

[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
  echo "unexpected ILSpy tag: $(jq -r .tag_name <<<"$rel")" >&2
  exit 1
}

url_x64="$(jq -r '[.assets[] | select(.name | test("^ILSpy_linux-x64_[0-9][0-9.]*\\.zip$")) | .browser_download_url]
            | if length == 1 then .[0] else empty end' <<<"$rel")"
url_arm="$(jq -r '[.assets[] | select(.name | test("^ILSpy_linux-arm64_[0-9][0-9.]*\\.zip$")) | .browser_download_url]
            | if length == 1 then .[0] else empty end' <<<"$rel")"
[ -n "$url_x64" ] && [ -n "$url_arm" ] && [ -n "$date" ] || {
  echo "failed to resolve ILSpy release" >&2
  exit 1
}
for u in "$url_x64" "$url_arm"; do
  case "$u" in
    https://github.com/icsharpcode/ILSpy/releases/download/*) ;;
    *) echo "refusing a download URL outside ILSpy's release host: $u" >&2; exit 1 ;;
  esac
  # GitHub release downloads answer a redirect to the object store, so follow
  # it with a one-byte range request instead of a bare HEAD (302 without -L).
  code="$(curl -fsSL -r 0-0 "$u" -o /dev/null -w '%{http_code}' || true)"
  case "$code" in 200 | 206) ;; *) echo "ILSpy names $version but $u answers $code" >&2; exit 1 ;; esac
done

echo "resolved ILSpy $version ($date): $url_x64 | $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x64" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"ilspy.zip", arch:"x86_64", url:$u},
     {filename:"ilspy.zip", arch:"aarch64", url:$ua}
   ]}'
