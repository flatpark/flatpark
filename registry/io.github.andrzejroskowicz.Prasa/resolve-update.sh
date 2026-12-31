#!/usr/bin/env bash
set -euo pipefail

curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/andrzejroskowicz/Prasa/releases/latest |
    jq -e '
      select(.tag_name | test("^v[0-9]+[.][0-9]+[.][0-9]+$"))
      | [.assets[] | select(.name == "Prasa-linux-x86_64.tar.gz" and .state == "uploaded")] as $assets
      | if ($assets | length) != 1 then error("Expected one Prasa Linux x86-64 archive") else
          {version: (.tag_name | ltrimstr("v")), releaseDate: .published_at[:10],
           sources: [{filename: "prasa.tar.gz", url: $assets[0].browser_download_url}]}
        end'
