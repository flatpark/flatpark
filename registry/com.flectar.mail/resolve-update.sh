#!/usr/bin/env bash
# Update resolver for Flectar Mail.
#
# Prints the latest release and its amd64 and arm64 .debs as JSON on stdout; logs go to
# stderr. Upstream publishes its preview builds (0.1.0-alpha.N) as regular
# releases, so releases/latest is the newest one.
set -euo pipefail

repo="flectar/mail"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need jq

rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
# Since 0.1.0-beta.2 the .deb is named after the tag and platform
# (flectar-mail-0.1.0-beta.2-linux-x64.deb); earlier releases used Debian's
# shape (flectar-mail_0.1.0.alpha.7_amd64.deb); arm64 follows the same
# shapes with linux-arm64 / _arm64. Match both by shape, not the
# tag. The same release carries the AppImage, .rpm and Flatpak bundle.
url_x86="$(jq -r '.assets[] | select(.name | test("^flectar-mail(-[0-9][0-9A-Za-z.+~-]*-linux-x64|_[0-9][0-9A-Za-z.+~-]*_amd64)\\.deb$")) | .browser_download_url' <<<"$rel")"
url_arm="$(jq -r '.assets[] | select(.name | test("^flectar-mail(-[0-9][0-9A-Za-z.+~-]*-linux-arm64|_[0-9][0-9A-Za-z.+~-]*_arm64)\\.deb$")) | .browser_download_url' <<<"$rel")"

[ -n "$version" ] && [ -n "$url_x86" ] && [ -n "$url_arm" ] || { echo "failed to resolve Flectar Mail release" >&2; exit 1; }
[ "$(wc -l <<<"$url_x86")" -eq 1 ] && [ "$(wc -l <<<"$url_arm")" -eq 1 ] || { echo "expected exactly one amd64 and one arm64 .deb" >&2; exit 1; }
echo "resolved flectar-mail $version ($date): $url_x86 $url_arm" >&2

jq -n --arg v "$version" --arg d "$date" --arg u "$url_x86" --arg ua "$url_arm" \
  '{version:$v, releaseDate:$d, sources:[
    {filename:"flectar-mail.deb", arch:"x86_64", url:$u},
    {filename:"flectar-mail.deb", arch:"aarch64", url:$ua}
  ]}'
