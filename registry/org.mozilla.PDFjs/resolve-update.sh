#!/usr/bin/env bash
set -euo pipefail

release="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    https://api.github.com/repos/mozilla/pdf.js/releases/latest)"

jq -e '
    (.tag_name | capture("^v(?<version>[0-9]+\\.[0-9]+\\.[0-9]+)$").version) as $version
    | (.published_at[0:10]) as $date
    | [.assets[] | select(.name == ("pdfjs-" + $version + "-dist.zip")) | .browser_download_url] as $urls
    | if ($urls | length) != 1 then error("expected one generic PDF.js distribution ZIP") else
        {version: $version, releaseDate: $date, sources: [{filename: "pdfjs.zip", url: $urls[0]}]}
      end
' <<< "$release"
