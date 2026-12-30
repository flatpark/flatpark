#!/usr/bin/env bash
# Update resolver for EBCrypto.
#
# Prints the latest release and its platform-independent zip as JSON on stdout;
# logs go to stderr. Upstream's zip was named EBCTFCodeBox-v<version>.zip up to
# 0.1.15, EBCrypto-v<version>.zip in 0.1.16 and EBCrypto-v<version>-Source.zip
# from 0.1.17 (the "all-platform web release", beside Windows-only builds);
# any of the three names is accepted, and exactly one must be present.
set -euo pipefail

repo="Henglie/EBCrypto"

rel="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"

jq -e '
  (.tag_name | capture("^v(?<v>[0-9]+\\.[0-9]+\\.[0-9]+)$").v) as $v
  | [.assets[] | select(.name == ("EBCrypto-v" + $v + "-Source.zip") or .name == ("EBCrypto-v" + $v + ".zip")
                           or .name == ("EBCTFCodeBox-v" + $v + ".zip"))
      | .browser_download_url] as $urls
  | if ($urls | length) != 1 then error("expected exactly one EBCrypto zip in " + .tag_name) else
      {version: $v, releaseDate: .published_at[0:10],
       sources: [{filename: "ebcrypto.zip", url: $urls[0]}]}
    end
' <<<"$rel"
