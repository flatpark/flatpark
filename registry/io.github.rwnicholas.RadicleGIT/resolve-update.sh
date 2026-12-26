#!/usr/bin/env bash
# Update resolver for RadicleGIT:
# 1. Resolves the latest official release tarball from rwnicholas/RadicleGIT
#    (emitted first so FlatPark's stale-release check tracks the app).
# 2. Resolves the latest official statically-linked Radicle CLI musl tarballs
#    (x86_64 and aarch64) and their SHA-256 digests from files.radicle.xyz.
# Prints { "version", "releaseDate", "sources": [...] } on stdout.
set -euo pipefail

repo="rwnicholas/RadicleGIT"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
release_date="$(jq -r '.published_at | split("T")[0]' <<<"$rel")"
app_url="$(jq -r --arg v "$version" \
  '[.assets[] | select(.name == ("radiclegit-v" + $v + ".tar.gz"))] |
   if length == 1 then .[0].browser_download_url else empty end' <<<"$rel")"

[ -n "$version" ] && [ -n "$release_date" ] && [ -n "$app_url" ] || {
  echo "failed to resolve RadicleGIT release tarball for version '${version}'" >&2
  exit 1
}

# Resolve latest official Radicle CLI musl release (x86_64 + aarch64)
rad_meta="$(curl -fsSL "https://files.radicle.xyz/releases/latest/radicle.json")"
rad_ver="$(jq -r '.version // empty' <<<"$rad_meta")"
[ -n "$rad_ver" ] || { echo "failed to resolve latest Radicle CLI version" >&2; exit 1; }

rad_x86_url="https://files.radicle.xyz/releases/${rad_ver}/radicle-${rad_ver}-x86_64-unknown-linux-musl.tar.xz"
rad_arm_url="https://files.radicle.xyz/releases/${rad_ver}/radicle-${rad_ver}-aarch64-unknown-linux-musl.tar.xz"
rad_x86_sha="$(curl -fsSL "${rad_x86_url}.sha256" | awk '{print $1}')"
rad_arm_sha="$(curl -fsSL "${rad_arm_url}.sha256" | awk '{print $1}')"

[ -n "$rad_x86_sha" ] && [ -n "$rad_arm_sha" ] || {
  echo "failed to resolve Radicle CLI sha256 digests for ${rad_ver}" >&2
  exit 1
}

jq -n \
  --arg v "$version" \
  --arg d "$release_date" \
  --arg app_url "$app_url" \
  --arg rx_url "$rad_x86_url" \
  --arg rx_sha "$rad_x86_sha" \
  --arg ra_url "$rad_arm_url" \
  --arg ra_sha "$rad_arm_sha" \
  '{
    version: $v,
    releaseDate: $d,
    sources: [
      { filename: "radiclegit.tar.gz", arch: "x86_64",  url: $app_url },
      { filename: "radiclegit.tar.gz", arch: "aarch64", url: $app_url },
      { filename: "radicle.tar.xz",    arch: "x86_64",  url: $rx_url, sha256: $rx_sha },
      { filename: "radicle.tar.xz",    arch: "aarch64", url: $ra_url, sha256: $ra_sha }
    ]
  }'
