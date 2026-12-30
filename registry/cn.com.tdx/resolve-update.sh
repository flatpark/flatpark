#!/usr/bin/env bash
# Update resolver for TDX (通达信金融终端, 32-bit) for Windows.
#
# The download page (https://www.tdx.com.cn/soft.html) loads its list from
# products/singledown.html, which names the release next to an unversioned
# installer URL:
#   ★ 金融终端V7.73 ... https://data.tdx.com.cn/level2/new_tdx.exe
# The 64-bit build is listed under the same name with （64位 after the version;
# only the label without it counts. The release date comes from the installer's
# Last-Modified. Between re-pins the terminal keeps itself current with its
# own updater (AutoUpEx.exe). The URL is unversioned and TDX re-cuts the
# installer under it without a new version, so the installer's Content-Length
# is reported as `size`: a changed size re-pins the same version. Prints
#   { "version": "7.73", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "new_tdx.exe", "url": "...", "size": N } ] }
# and logs to stderr.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq; need date; need grep

page="https://www.tdx.com.cn/products/singledown.html"
url="https://data.tdx.com.cn/level2/new_tdx.exe"

html="$(curl -fsSL -A 'Mozilla/5.0' "$page")"
# Here-strings, not `printf | grep -q`: an early-exiting reader makes printf
# hit SIGPIPE, and pipefail then fails the whole pipeline.
version="$(grep -oE '金融终端V[0-9]+(\.[0-9]+)+(&nbsp;|[[:space:]]|<)' <<<"$html" | head -n1 | grep -oE '[0-9]+(\.[0-9]+)+' || true)"
[ -n "$version" ] || { echo "no 32-bit 金融终端 version on $page" >&2; exit 1; }
grep -qF "$url" <<<"$html" || { echo "$url not linked from $page" >&2; exit 1; }

headers="$(curl -fsSI "$url" | tr -d '\r')"
last_modified="$(sed -nE 's/^[Ll]ast-[Mm]odified:[[:space:]]*(.+)$/\1/p' <<<"$headers" | head -n1)"
[ -n "$last_modified" ] || { echo "no Last-Modified header from $url" >&2; exit 1; }
size="$(sed -nE 's/^[Cc]ontent-[Ll]ength:[[:space:]]*([0-9]+)$/\1/p' <<<"$headers" | tail -n1)"
[ -n "$size" ] || { echo "no Content-Length header from $url" >&2; exit 1; }
date="$(date -u -d "$last_modified" +%Y-%m-%d)"
echo "resolved TDX $version ($date)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --argjson s "$size" \
  '{version:$v, releaseDate:$d, sources:[{filename:"new_tdx.exe", url:$u, size:$s}]}'
