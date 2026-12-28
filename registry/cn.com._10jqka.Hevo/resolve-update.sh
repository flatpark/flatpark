#!/usr/bin/env bash
# Update resolver for THS Hevo (同花顺远航版) for Windows.
#
# The download center's button is a numeric id that redirects to a versioned
# installer,
#   https://sp.thsi.cn/.../downloadcenter/THS_hevo_gc_<version>.exe
# so the version is read from the redirect target. Prints
#   { "version": "15.2.1.18", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "hevo-setup.exe", "url": "..." } ] }
# and logs to stderr. releaseDate is the installer's Last-Modified date.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

# The download center answers 403 to curl's default User-Agent and resets
# connections from GitHub's runners now and then (#883), hence the retries.
entry="https://download.10jqka.com.cn/index/download/id/275/"
url="$(curl -fsS --retry 3 --retry-all-errors -A 'Mozilla/5.0' -o /dev/null -w '%{redirect_url}' "$entry")"
[[ "$url" =~ ^https://[a-zA-Z0-9.-]+\.thsi\.cn/[^[:space:]\?#]*/THS_hevo_gc_([0-9]+(\.[0-9]+)+)\.exe$ ]] || { echo "unexpected download link: ${url:-none}" >&2; exit 1; }
version="${BASH_REMATCH[1]}"
last_modified="$(curl -fsSI --globoff --retry 3 --retry-all-errors "$url" | sed -n 's/^[Ll]ast-[Mm]odified:[[:space:]]*//p' | tr -d '\r')"
date="$(date -u -d "$last_modified" +%Y-%m-%d 2>/dev/null || date -u +%Y-%m-%d)"
echo "resolved THS Hevo $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"hevo-setup.exe", url:$u}]}'
