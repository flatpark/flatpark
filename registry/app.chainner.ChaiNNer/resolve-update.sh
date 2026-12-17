#!/bin/sh
set -eu

release="$(curl -fsSL --retry 3 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/chaiNNer-org/chaiNNer/releases/latest)"
printf '%s\n' "$release" | jq -e '
    (.tag_name | capture("^v?(?<version>[0-9]+\\.[0-9]+\\.[0-9]+)$").version) as $version
    | [.assets[] | select(.name == ("chaiNNer_" + $version + "-x64-linux-debian.deb"))] as $assets
    | if ($assets | length) != 1 then
        error("expected one chaiNNer amd64 Debian release asset")
      else
        {version: $version, releaseDate: .published_at[:10],
         sources: [{filename: "app.deb", url: $assets[0].browser_download_url}]}
      end
'
