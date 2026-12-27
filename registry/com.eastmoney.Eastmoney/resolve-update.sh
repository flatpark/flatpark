#!/usr/bin/env bash
# Update resolver for Eastmoney (东方财富) for Windows.
#
# The download page links one unversioned installer,
#   https://swdlcdn.eastmoney.com/swc8_free_new/dfcft8.exe
# with no version endpoint beside it, so the version anchor is the installer's
# Last-Modified date (as com.schwab.thinkorswim does). It bumps whenever
# Eastmoney publishes a new installer, which is what triggers a re-pin; between
# re-pins the program keeps itself current with its own updater. Prints
#   { "version": "YYYY.MM.DD", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "dfcft8.exe", "url": "..." } ] }
# and logs to stderr.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq; need date

url="https://swdlcdn.eastmoney.com/swc8_free_new/dfcft8.exe"
last_modified="$(curl -fsSI "$url" | sed -nE 's/^[Ll]ast-[Mm]odified:[[:space:]]*(.+)\r?$/\1/p' | tr -d '\r' | head -n1)"
[ -n "$last_modified" ] || { echo "no Last-Modified header from $url" >&2; exit 1; }
version="$(date -u -d "$last_modified" +%Y.%m.%d)"
date="$(date -u -d "$last_modified" +%Y-%m-%d)"
echo "resolved Eastmoney installer $version (Last-Modified: $last_modified)" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"dfcft8.exe", url:$u}]}'
