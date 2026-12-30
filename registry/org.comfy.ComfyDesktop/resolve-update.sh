#!/bin/sh
set -eu
# ToDesktop publishes the stable Linux release and immutable build filenames.
# GitHub releases carry notes but no binary assets. latest-linux.yml lists the
# amd64 builds and latest-linux-arm64.yml lists the arm64 builds.
base=https://download.todesktop.com/241130tqe9q3y
x64="$(curl -fsSL --retry 3 "$base/latest-linux.yml")"
arm="$(curl -fsSL --retry 3 "$base/latest-linux-arm64.yml")"
BASE="$base" X64="$x64" ARM="$arm" python3 -c '
import json, os, re, sys
def field(text, name):
    match = re.search(r"^" + name + r":\s*(.+)$", text, re.M)
    if not match:
        raise SystemExit("missing vendor metadata: " + name)
    return match.group(1).strip().strip(chr(39) + chr(34))
def find_deb(text, version, deb_arch):
    pattern = r"comfyui-desktop-2-" + re.escape(version) + r"-build-[A-Za-z0-9]+-" + deb_arch + r"\.deb"
    debs = sorted(set(re.findall(r"^\s*-?\s*url:\s*[\x27\x22]?(" + pattern + r")[\x27\x22]?\s*$", text, re.M)))
    if len(debs) != 1:
        raise SystemExit("expected exactly one Linux %s .deb, found %d" % (deb_arch, len(debs)))
    return debs[0]
x64_text = os.environ["X64"]
arm_text = os.environ["ARM"]
version = field(x64_text, "version")
if field(arm_text, "version") != version:
    raise SystemExit("amd64 and arm64 feed versions differ")
if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
    raise SystemExit("expected stable release")
base = os.environ["BASE"]
print(json.dumps({
    "version": version,
    "releaseDate": field(x64_text, "releaseDate")[:10],
    "sources": [
        {"filename": "app.deb", "arch": "x86_64", "url": base + "/" + find_deb(x64_text, version, "amd64")},
        {"filename": "app.deb", "arch": "aarch64", "url": base + "/" + find_deb(arm_text, version, "arm64")},
    ],
}))
'
