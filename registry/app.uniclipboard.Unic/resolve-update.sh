#!/usr/bin/env bash
set -euo pipefail
# The repository also publishes mobile releases, so /latest is not desktop-specific.
curl -fsSL --retry 3 'https://api.github.com/repos/UniClipboard/UniClipboard/releases?per_page=100' |
  jq -e 'first(.[] | select(.draft == false and .prerelease == false and (.tag_name | startswith("desktop/v")))) |
    (.tag_name | ltrimstr("desktop/v")) as $v |
    [.assets[] | select(.name == "uniclipboard-\($v)-linux-amd64.deb")] as $files |
    if ($files | length) != 1 then error("expected one desktop amd64 deb") else
      {version:$v, releaseDate:.published_at[:10], sources:[{filename:"uniclipboard.deb",url:$files[0].browser_download_url}]}
    end'
