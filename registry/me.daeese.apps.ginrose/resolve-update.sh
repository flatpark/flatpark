#!/usr/bin/env bash
# Update resolver for Ginrose.
#
# Ginrose's developer publishes the official builds as releases of
# nunreasonable/ginrose, the repository that builds Ginrose, Ginrose Studio and
# Rosemary. (They used to be in nunreasonable/ginrose-flatpak.) The repository
# holds releases of other products too: Ginrose Studio's (tag
# studio-v<version>) and older arm64 prereleases of Ginrose (tag
# ginrose-arm64-<version>). Ginrose's own are tagged
# v<version>, so /releases/latest can't be used: it would return whichever
# product was published last.
#
# The newest v<version> release is the one picked, by publish date. A release
# that lacks one of the four files this package pins fails here, instead of
# falling back to an older release (<arch> is x86_64 or aarch64):
#   ginrose-<version>-<arch>.tar.gz   the launcher and its licence
#   rosemary-ginrose-<arch>           Ginrose's build of Rosemary, a plain binary
# The release also has an Arch, Debian and RPM package, FreeBSD builds and the
# Flatpak bundle itself; none of those is used.
#
# Prints { version, releaseDate, releaseUrl, sources } as JSON on stdout.
set -euo pipefail

repo="nunreasonable/ginrose"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

releases="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases?per_page=100")"

rel="$(jq -ce '[.[] | select(.draft == false and .prerelease == false)
                    | select(.tag_name | test("^v[0-9]+(\\.[0-9]+)*$"))]
               | sort_by(.published_at) | last // empty' <<<"$releases")"
[ -n "$rel" ] || { echo "no v<version> release in $repo" >&2; exit 1; }

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
url="$(jq -r '.html_url' <<<"$rel")"

# Anchored: `ginrose-<version>-x86_64-freebsd.tar.gz` sits beside it and must
# not match. All four assets must exist; a release without one fails here instead
# of pinning half a package.
asset() {
    jq -r --arg re "$1" \
        '[.assets[] | select(.name | test($re)) | .browser_download_url] | first // empty' <<<"$rel"
}
tarball_x86="$(asset '^ginrose-[0-9][0-9.]*-x86_64\.tar\.gz$')"
rosemary_x86="$(asset '^rosemary-ginrose-x86_64$')"
tarball_arm="$(asset '^ginrose-[0-9][0-9.]*-aarch64\.tar\.gz$')"
rosemary_arm="$(asset '^rosemary-ginrose-aarch64$')"

[ -n "$version" ] && [ -n "$tarball_x86" ] && [ -n "$rosemary_x86" ] && [ -n "$tarball_arm" ] && [ -n "$rosemary_arm" ] \
    || { echo "failed to resolve the release: version='$version'" >&2; exit 1; }

jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
    --arg tx "$tarball_x86" --arg rx "$rosemary_x86" \
    --arg ta "$tarball_arm" --arg ra "$rosemary_arm" \
    '{version: $v, releaseDate: $d, releaseUrl: $u,
      sources: [
        {filename: "ginrose.tar.gz", arch: "x86_64",  url: $tx},
        {filename: "rosemary",       arch: "x86_64",  url: $rx},
        {filename: "ginrose.tar.gz", arch: "aarch64", url: $ta},
        {filename: "rosemary",       arch: "aarch64", url: $ra}
      ]}'
