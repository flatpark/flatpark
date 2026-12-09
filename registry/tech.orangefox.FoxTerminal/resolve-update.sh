#!/usr/bin/env bash
set -euo pipefail

# Use GitLab's latest published release. The tag pipeline adds the x86_64
# archive to the release after uploading it to the upstream package registry.
project=84122037
curl -fsSL "https://gitlab.com/api/v4/projects/$project/releases/permalink/latest" |
    jq -e '
        (.tag_name | ltrimstr("v")) as $version
        | ("foxterminal-" + $version + "-x86_64.tar.gz") as $archive
        | [.assets.links[] | select(.name == $archive) | .url] as $urls
        | if ($urls | length) != 1 then
            error("Expected one release asset named " + $archive)
          else
            {
                version: $version,
                releaseDate: .released_at[0:10],
                releaseUrl: ._links.self,
                sources: [{filename: "foxterminal.tar.gz", url: $urls[0]}]
            }
          end
    '
