#!/usr/bin/env bash
# Latest RSCode release from GitHub. Tags are v<VS Code version>.<port
# revision> (v1.150.0.1); the Linux tarballs are
# RSCode-<version>-linux-{x64,arm64}.tar.gz. Insider builds are marked
# prerelease, so releases/latest skips them.
set -euo pipefail
repo="rokartur/rscode"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
asset() {
  jq -r --arg n "RSCode-$version-linux-$1.tar.gz" \
    '.assets[] | select(.name == $n) | .browser_download_url' <<<"$rel"
}
url="$(asset x64)"
url_arm="$(asset arm64)"
[ -n "$version" ] && [ -n "$url" ] && [ -n "$url_arm" ] || {
  echo "failed to resolve RSCode Linux tarballs for $version" >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url" --arg ua "$url_arm" \
  --arg r "https://github.com/$repo/releases/tag/v$version" \
  '{version:$v, releaseDate:$d, releaseUrl:$r, sources:[
     {filename:"rscode.tar.gz", arch:"x86_64",  url:$u},
     {filename:"rscode.tar.gz", arch:"aarch64", url:$ua}
   ]}'
