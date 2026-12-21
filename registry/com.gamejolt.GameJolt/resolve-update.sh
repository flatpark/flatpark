#!/usr/bin/env bash
# Follow the versioned installer on the packaging repo's flatpark branch.
# Resolve the commit once so the metadata and installer always match.
set -euo pipefail
repo=jedace07/com.gamejolt.GameJolt
commit=$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    "https://api.github.com/repos/$repo/commits/flatpark" | jq -er .sha)
base="https://raw.githubusercontent.com/$repo/$commit"
curl -fsSL "$base/com.gamejolt.GameJolt.metainfo.xml" |
    python3 -c '
import json, sys, xml.etree.ElementTree as ET
release = ET.parse(sys.stdin).find("./releases/release")
name = "game-jolt-client.sh"
print(json.dumps({"version": release.attrib["version"], "releaseDate": release.attrib["date"],
                  "sources": [{"filename": name, "url": sys.argv[1] + "/" + name, "arch": "x86_64"}]}))
' "$base"
