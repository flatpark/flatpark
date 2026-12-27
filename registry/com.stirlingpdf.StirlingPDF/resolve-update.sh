#!/usr/bin/env bash
# Update resolver for Stirling PDF.
#
# Prints the current version + the Linux x86_64 .deb as JSON on stdout, then
# the two tools the app bundles that have releases of their own, Ghostscript
# and qpdf:
#   { "version": "2.14.3", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "stirling-pdf.deb", "url": "..." },
#                  { "filename": "ghostscript-snap.tgz", ... },
#                  { "filename": "qpdf.zip", ... } ] }
# The app's .deb stays first: check-stale.mjs reads the first GitHub download.
# update-pins.mjs re-pins a tool that moved without adding a <release>.
# Logs go to stderr. No hashing, no manifest rewriting - FlatPark downloads the
# URL and computes the extra-data sha256/size at build time. The version is
# compared against the latest <release> in the AppStream metainfo.
set -euo pipefail

repo="Stirling-Tools/Stirling-PDF"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

# Tags are `v<version>`.
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# The Linux desktop build we package. The asset name carries no version, so it
# is matched exactly - the .rpm and the AppImage of the same build, the server
# jars and the macOS/Windows artifacts are all skipped.
url="$(jq -r '.assets[] | select(.name == "Stirling-PDF-linux-x86_64.deb") | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve stirling-pdf release" >&2; exit 1; }
echo "resolved stirling-pdf $version ($date): $url" >&2

# latest_release <owner/repo>: the newest non-draft, non-prerelease release.
latest_release() {
  curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/$1/releases/latest" |
    jq -ce 'if .draft != false or .prerelease != false then error(.html_url + ": draft or prerelease") else . end'
}

# Ghostscript: Artifex's snap. The tag drops the dots (gs10080) while the snap
# name carries the dotted version (gs_10.08.0_amd64_snap.tgz); the two must
# agree, so a renamed asset or an odd tag fails here instead of being pinned.
gs="$(latest_release ArtifexSoftware/ghostpdl-downloads)"
gs_url="$(jq -er '
  .tag_name as $t
  | [.assets[] | select(.name | test("^gs_[0-9]+\\.[0-9]{2}\\.[0-9]+_amd64_snap\\.tgz$"))]
  | if length != 1 then error("ghostscript: expected one amd64 snap") else .[0] end
  | (.name | capture("^gs_(?<v>[^_]+)_").v) as $v
  | if $t != "gs" + ($v | gsub("\\."; "")) then error("ghostscript: tag \($t) does not match snap \(.name)")
    elif .browser_download_url != "https://github.com/ArtifexSoftware/ghostpdl-downloads/releases/download/\($t)/\(.name)" then error("ghostscript: unexpected asset URL")
    else .browser_download_url end' <<<"$gs")"

# qpdf: the project's own self-contained Linux x86_64 build.
qpdf="$(latest_release qpdf/qpdf)"
qpdf_url="$(jq -er '
  .tag_name as $t
  | if ($t | test("^v[0-9]+(\\.[0-9]+)*$") | not) then error("qpdf: unexpected tag " + $t) else . end
  | "qpdf-\($t | ltrimstr("v"))-bin-linux-x86_64.zip" as $name
  | [.assets[] | select(.name == $name)]
  | if length != 1 then error("qpdf: expected one " + $name)
    elif .[0].browser_download_url != "https://github.com/qpdf/qpdf/releases/download/\($t)/\($name)" then error("qpdf: unexpected asset URL")
    else .[0].browser_download_url end' <<<"$qpdf")"
echo "resolved ghostscript $gs_url, qpdf $qpdf_url" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg g "$gs_url" --arg q "$qpdf_url" \
  '{version:$v, releaseDate:$d, sources:[
     {filename:"stirling-pdf.deb", url:$u},
     {filename:"ghostscript-snap.tgz", arch:"x86_64", url:$g},
     {filename:"qpdf.zip", arch:"x86_64", url:$q}
   ]}'
