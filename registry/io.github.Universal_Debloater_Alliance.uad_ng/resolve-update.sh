#!/usr/bin/env bash
# Update resolver for UAD-ng. Prints the UAD-ng release first, then Google's
# Android platform-tools (adb), which has releases of its own: update-pins.mjs
# re-pins platform-tools when it moves without adding a <release>.
set -euo pipefail
repo=Universal-Debloater-Alliance/universal-android-debloater-next-generation
rel="$(curl -fsSL --max-time 60 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
  "https://api.github.com/repos/$repo/releases/latest")"

# platform-tools: the newest stable (channel-0, no preview) Linux archive in
# Google's SDK repository, by its versioned URL. The repository lists a size
# (and a sha1, which is not a sha256 pin), reported so a re-cut is noticed.
repo_xml="$(curl -fsSL --max-time 60 https://dl.google.com/android/repository/repository2-3.xml)"
platform_tools="$(python3 -c '
import json, sys, xml.etree.ElementTree as ET
releases = []
for package in ET.fromstring(sys.stdin.read()).findall("remotePackage"):
    channel = package.find("channelRef")
    if package.get("path") != "platform-tools" or channel is None or channel.get("ref") != "channel-0":
        continue
    revision = package.find("revision")
    if revision is None or revision.find("preview") is not None:
        continue
    version = tuple(int(revision.findtext(part, "0")) for part in ("major", "minor", "micro"))
    for archive in package.findall("archives/archive"):
        if archive.findtext("host-os") != "linux":
            continue
        name = archive.findtext("complete/url", "")
        size = int(archive.findtext("complete/size", "0"))
        if name != "platform-tools_r%d.%d.%d-linux.zip" % version or size <= 0:
            raise SystemExit("platform-tools: unexpected Linux archive " + name)
        releases.append((version, name, size))
if not releases:
    raise SystemExit("platform-tools: no stable Linux release")
newest = max(r[0] for r in releases)
matches = [r for r in releases if r[0] == newest]
if len(matches) != 1:
    raise SystemExit("platform-tools: expected one Linux archive for the newest release")
_, name, size = matches[0]
print(json.dumps({"filename": "platform-tools.zip", "arch": "x86_64",
                  "url": "https://dl.google.com/android/repository/" + name, "size": size}))
' <<<"$repo_xml")"
echo "resolved platform-tools $(jq -r .url <<<"$platform_tools")" >&2

jq -e --argjson pt "$platform_tools" '
  [.assets[] | select(.name == "uad-ng-noselfupdate-linux.tar.gz")] as $assets |
  if ($assets | length) != 1 then error("expected one Linux tarball without self-updates")
  else {
    version: (.tag_name | ltrimstr("v")),
    releaseDate: (.published_at | split("T")[0]),
    sources: [{filename: "uad-ng.tar.gz", url: $assets[0].browser_download_url, arch: "x86_64"}, $pt]
  } end' <<<"$rel"
