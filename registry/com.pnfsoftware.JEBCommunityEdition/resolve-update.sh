#!/usr/bin/env bash
# Resolve the latest JEB Community Edition release from PNF Software's official
# download redirect and the latest Eclipse Temurin 21 JDK for x86_64 and aarch64.
set -euo pipefail

auth=()
if [ -n "${GITHUB_TOKEN:-}" ]; then
    auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

# Follow PNF Software's official Community Edition redirect with HEAD only.
headers="$(curl -fsSIL --max-time 60 "https://www.pnfsoftware.com/dl?jeb4ce")"
final_url="$(awk 'tolower($1)=="location:" {u=$2} END {gsub(/\r/,"",u); print u}' <<<"$headers")"
[ -n "$final_url" ] || { echo "failed to resolve JEB CE redirect URL" >&2; exit 1; }

case "$final_url" in
    https://*) ;;
    *) echo "unexpected non-HTTPS redirect URL: $final_url" >&2; exit 1 ;;
esac

fname="${final_url##*/}"
if [[ ! "$fname" =~ ^jeb-ce-([0-9]+\.[0-9]+\.[0-9]+\.[0-9]{12})-JEBDecompiler-[0-9]+\.zip$ ]]; then
    echo "unexpected JEB CE archive filename: $fname" >&2
    exit 1
fi
version="${BASH_REMATCH[1]}"

# Extract Content-Length and Last-Modified from the final response headers.
size="$(awk 'tolower($1)=="content-length:" {s=$2} END {gsub(/\r/,"",s); print s}' <<<"$headers")"
last_mod="$(awk 'tolower($1)=="last-modified:" {sub(/^[^:]+:[[:space:]]*/,""); m=$0} END {gsub(/\r/,"",m); print m}' <<<"$headers")"
release_date=""
if [ -n "$last_mod" ]; then
    release_date="$(date -u -d "$last_mod" +%Y-%m-%d 2>/dev/null || true)"
fi

if [[ ! "$size" =~ ^[0-9]+$ ]] || [ "$size" -le 0 ]; then
    echo "failed to read Content-Length for $final_url" >&2
    exit 1
fi

# Resolve latest Eclipse Temurin 21 JDK tarballs for x86_64 and aarch64.
jdk_rel="$(curl -fsSL --max-time 60     "https://api.github.com/repos/adoptium/temurin21-binaries/releases/latest"     "${auth[@]}")"

jdk_x64="$(jq -r '
    [.assets[] | select(.name | test("^OpenJDK21U-jdk_x64_linux_hotspot_.*\\.tar\\.gz$"))]
    | if length == 1 then .[0].browser_download_url
      else error("expected exactly one Temurin 21 x64 Linux JDK tarball") end
' <<<"$jdk_rel")"

jdk_arm64="$(jq -r '
    [.assets[] | select(.name | test("^OpenJDK21U-jdk_aarch64_linux_hotspot_.*\\.tar\\.gz$"))]
    | if length == 1 then .[0].browser_download_url
      else error("expected exactly one Temurin 21 aarch64 Linux JDK tarball") end
' <<<"$jdk_rel")"

echo "resolved JEB CE $version (${release_date:-undated}, $size bytes): $final_url" >&2
echo "resolved Temurin 21 JDK x86_64: $jdk_x64" >&2
echo "resolved Temurin 21 JDK aarch64: $jdk_arm64" >&2

jq -n     --arg v "$version"     --arg d "$release_date"     --arg u "$final_url"     --argjson s "$size"     --arg jx "$jdk_x64"     --arg ja "$jdk_arm64"     '{
        version: $v,
        releaseUrl: "https://www.pnfsoftware.com/jeb/changelog",
        sources: [
            { filename: "jeb-ce.zip", arch: "x86_64", url: $u, size: $s },
            { filename: "jeb-ce.zip", arch: "aarch64", url: $u, size: $s },
            { filename: "temurin-jdk.tar.gz", arch: "x86_64", url: $jx },
            { filename: "temurin-jdk.tar.gz", arch: "aarch64", url: $ja }
        ]
    } + (if $d != "" then { releaseDate: $d } else {} end)'
