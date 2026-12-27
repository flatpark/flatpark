#!/usr/bin/env bash
# Update resolver for Lark.
#
# Lark's download page reads https://www.larksuite.com/api/downloads, which
# lists every platform's current build. The Linux .deb entries are
#   .versions.Linux_deb_x64 / .versions.Linux_deb_arm
# with "version_number": "Linux-x64-deb@V<version>", a versioned
# "download_link" and "release_time" (Unix seconds). Prints
#   { "version": "8.4.24", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "lark.deb", "arch": "x86_64", "url": "..." }, ... ] }
# and logs to stderr. The feed's "hash" is an MD5, so no sha256 is passed on:
# update-pins downloads the files.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

api="https://www.larksuite.com/api/downloads"
json="$(curl -fsSL "$api")"
printf '%s\n' "$json" | jq -e '.versions' >/dev/null 2>&1 || { echo "unexpected answer from $api" >&2; exit 1; }

field() { printf '%s\n' "$json" | jq -r --arg k "$1" --arg f "$2" '.versions[$k][$f] // empty'; }
ver_of() { sed -n 's/^Linux-[a-z0-9]*-deb@V\([0-9][0-9.]*[0-9]\)$/\1/p' <<<"$1"; }

version="$(ver_of "$(field Linux_deb_x64 version_number)")"
version_arm="$(ver_of "$(field Linux_deb_arm version_number)")"
url="$(field Linux_deb_x64 download_link)"
url_arm="$(field Linux_deb_arm download_link)"
released="$(field Linux_deb_x64 release_time)"

[ -n "$version" ] && [ -n "$url" ] && [ -n "$url_arm" ] || { echo "failed to resolve Lark's Linux .deb from $api" >&2; exit 1; }
[ "$version" = "$version_arm" ] || { echo "x64 ($version) and arm64 ($version_arm) builds differ" >&2; exit 1; }

# Pinned unattended, so accept only Lark's own download host and a file named
# for this version and arch.
check() {
  case "$1" in
    https://lf16-larkversion.larksuitecdn.com/obj/lark-version-sg/*/Lark-linux_"$2"-"$version".deb) ;;
    *) echo "refusing unexpected download URL: $1" >&2; exit 1 ;;
  esac
}
check "$url" x64
check "$url_arm" arm64

date="$(date -u -d "@${released:-x}" +%Y-%m-%d 2>/dev/null || date -u +%Y-%m-%d)"
echo "resolved Lark $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"lark.deb", arch:"x86_64",  url:$u},
     {filename:"lark.deb", arch:"aarch64", url:$ua}
   ]}'
