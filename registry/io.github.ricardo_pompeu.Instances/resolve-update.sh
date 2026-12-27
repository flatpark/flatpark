#!/bin/sh
set -eu
release=$(curl -fsSL https://api.github.com/repos/ricardo-pompeu/Instances/releases/latest)
printf '%s\n' "$release" | jq -e '
  (.tag_name | ltrimstr("v")) as $version |
  (.assets[] | select(.name == ("instances-" + $version + "-linux-x86_64.tar.gz"))) as $asset |
  {version: $version, releaseDate: (.published_at[:10]), releaseUrl: .html_url,
   sources: [{filename: "instances.tar.gz", url: $asset.browser_download_url}]}'
