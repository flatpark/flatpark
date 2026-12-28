#!/usr/bin/env bash
# Update resolver for WeCom (企业微信) for Windows.
#
# The download page's link redirects to a versioned installer,
#   https://dldir1.qq.com/wework/work_weixin/WeCom_<version>.exe
# so the version is read from the redirect target. Prints
#   { "version": "5.0.16.6016", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "WeCom-setup.exe", "url": "..." } ] }
# and logs to stderr. releaseDate is the installer's Last-Modified date.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

entry="https://work.weixin.qq.com/wework_admin/commdownload?platform=win&from=wwindex"
url="$(curl -fsS -o /dev/null -w '%{redirect_url}' "$entry")"
# Check the authority before probing the redirect target.
[[ "$url" =~ ^https://dldir1\.qq\.com(/[^[:space:]\?#]*)?/WeCom_([0-9][0-9.]*[0-9])\.exe$ ]] || { echo "unexpected download link: ${url:-none}" >&2; exit 1; }
version="${BASH_REMATCH[2]}"
last_modified="$(curl -fsSI "$url" | sed -n 's/^[Ll]ast-[Mm]odified:[[:space:]]*//p' | tr -d '\r')"
date="$(date -u -d "$last_modified" +%Y-%m-%d 2>/dev/null || date -u +%Y-%m-%d)"
echo "resolved WeCom $version ($date): $url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"WeCom-setup.exe", url:$u}]}'
