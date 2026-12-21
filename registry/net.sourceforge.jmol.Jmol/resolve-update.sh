#!/usr/bin/env bash
set -euo pipefail

# SourceForge's latest-download redirect identifies the stable binary archive.
# Drop its transient query string and emit only the versioned download URL.
url=$(curl -fsSI --max-time 30 https://sourceforge.net/projects/jmol/files/latest/download |
    awk 'tolower($1) == "location:" { sub(/[?\r].*$/, "", $2); print $2 }')
pattern='^https://downloads\.sourceforge\.net/project/jmol/Jmol/Version%20([0-9]+\.[0-9]+)/Jmol(-|%20)([0-9]+\.[0-9]+\.[0-9]+)/Jmol-([0-9]+\.[0-9]+\.[0-9]+)-binary\.(zip|tar\.gz)$'
if [[ ! $url =~ $pattern || ${BASH_REMATCH[3]} != "${BASH_REMATCH[4]}" ||
    ${BASH_REMATCH[3]%.*} != "${BASH_REMATCH[1]}" ]]; then
    printf 'Unexpected Jmol release URL: %s\n' "$url" >&2
    exit 1
fi
version=${BASH_REMATCH[3]}

curl -fsSL --max-time 30 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/adoptium/temurin11-binaries/releases/latest |
    jq -e --arg version "$version" --arg url "$url" '
      [.assets[] | select(.name | test("^OpenJDK11U-jre_x64_linux_hotspot_[0-9._]+\\.tar\\.gz$"))]
      | if length == 1 then .[0] else error("expected one Temurin 11 Linux x64 JRE") end
      | {version: $version, sources: [
          {filename: "jmol-archive", arch: "x86_64", url: $url},
          {filename: "jre.tar.gz", arch: "x86_64", url: .browser_download_url}
        ]}
    '
