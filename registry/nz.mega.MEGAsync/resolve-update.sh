#!/usr/bin/env bash
# Update resolver for MEGAsync.
#
# MEGA's Linux packages link the distribution's Qt and use its private API,
# so they run only on that exact Qt; jing2uo/megasync-release bundles MEGA's
# Debian build with that Qt on GitHub Actions. Prints its latest release as
# JSON on stdout:
#   { "version": "7.0.0", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "megasync.tar.zst", "url": "..." } ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="jing2uo/megasync-release"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

# A rebuild of the same upstream version is published as v<ver>-<rev>; the
# revision stays in the version so a re-pin is picked up.
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.assets[] | select(.name | test("^megasync-.*-x86_64\\.tar\\.zst$")) | .browser_download_url' <<<"$rel" | head -n1)"
url_arm="$(jq -r '.assets[] | select(.name | test("^megasync-.*-aarch64\\.tar\\.zst$")) | .browser_download_url' <<<"$rel" | head -n1)"

[ -n "$version" ] && [ -n "$url" ] && [ -n "$url_arm" ] || { echo "failed to resolve MEGAsync release" >&2; exit 1; }
echo "resolved MEGAsync $version ($date): $url $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[{filename:"megasync.tar.zst", arch:"x86_64", url:$u}, {filename:"megasync.tar.zst", arch:"aarch64", url:$ua}]}'
