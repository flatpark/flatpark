#!/usr/bin/env bash
set -euo pipefail

curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  https://api.github.com/repos/pyluyten/coconut/releases/latest |
  jq -e '
    (.tag_name | ltrimstr("v")) as $v |
    [.assets[] | select(.name == "coconut-\($v)-linux-x86_64.tar.gz")] as $linux |
    if ($linux | length) != 1 then error("Expected one Coconut Linux x86_64 tarball")
    else {version: $v, releaseDate: .published_at[:10],
          sources: [{filename: "coconut.tar.gz", url: $linux[0].browser_download_url}]}
    end'
