#!/usr/bin/env bash
# Resolve the latest microsoft-edge-dev from Microsoft's Edge apt repository.
#
# The resolver only discovers URLs and release metadata. FlatPark's
# update-pins.mjs downloads each package and computes its sha256 and size.
# Microsoft publishes Edge for Linux on amd64 only; the repository's arm64
# index is empty.
set -euo pipefail

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl
need jq

repo_root="https://packages.microsoft.com/repos/edge"

# The Packages index keeps every past build of every channel, in no particular
# order: take the highest microsoft-edge-dev version.
read -r version file < <(
    curl -fsSL "$repo_root/dists/stable/main/binary-amd64/Packages" | awk '
        BEGIN { RS=""; FS="\n" }
        {
            package = version = filename = ""
            for (i = 1; i <= NF; i++) {
                split($i, kv, ": ")
                if (kv[1] == "Package") package = kv[2]
                if (kv[1] == "Version") version = kv[2]
                if (kv[1] == "Filename") filename = kv[2]
            }
            if (package == "microsoft-edge-dev") print version, filename
        }' | sort -V | tail -n 1
)

[ -n "${file:-}" ] || { echo "failed to resolve microsoft-edge-dev" >&2; exit 1; }

echo "resolved Edge Dev $version" >&2
jq -n --arg v "${version%-1}" --arg x "$repo_root/$file" \
    '{version:$v, sources:[{filename:"edge.deb", arch:"x86_64", url:$x}]}'
