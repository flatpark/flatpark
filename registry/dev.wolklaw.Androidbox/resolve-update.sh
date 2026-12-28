#!/bin/sh
set -eu

exec python3 - <<'PY'
import json
import os
import re
import urllib.request

repo = "Wolklaw/AndroidBox"

def fetch(url, headers=None, token=None):
    request = urllib.request.Request(url, headers=headers or {})
    if token:
        request.add_unredirected_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.read()

api_headers = {"Accept": "application/vnd.github+json"}
release = json.loads(fetch(f"https://api.github.com/repos/{repo}/releases/latest", api_headers, os.environ.get("GITHUB_TOKEN")))
tag = release["tag_name"]
if not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
    raise SystemExit(f"unexpected Androidbox release tag: {tag}")
version = tag[1:]
asset_name = f"Androidbox-{version}-linux.tar.gz"
asset = next((item for item in release["assets"] if item["name"] == asset_name), None)
if not asset or not re.fullmatch(r"sha256:[a-f0-9]{64}", asset.get("digest") or ""):
    raise SystemExit(f"missing release asset or SHA-256: {asset_name}")

# Follow the exact Linux dependencies in the release. Stop on changes to the
# dependency list so new requirements cannot slip past the offline unpack.
requirements = fetch(
    f"https://raw.githubusercontent.com/{repo}/{tag}/requirements.txt"
).decode()
versions = {}
for line in requirements.splitlines():
    requirement, _, marker = line.split("#", 1)[0].strip().partition(";")
    if not requirement or marker.strip() == 'sys_platform == "win32"':
        continue
    match = re.fullmatch(r"([a-zA-Z0-9-]+)==([a-zA-Z0-9.]+)", requirement.strip())
    if not match or marker:
        raise SystemExit(f"review new Androidbox requirement: {line}")
    versions[match[1].lower()] = match[2]

if set(versions) != {"pyside6-essentials", "grpcio", "protobuf", "pysdl2", "av"}:
    raise SystemExit(f"review changed Androidbox requirements: {versions}")
versions["shiboken6"] = versions["pyside6-essentials"]
# grpcio 1.84 requires typing-extensions ~=4.12. This is a fixed compatible pin.
versions["typing-extensions"] = "4.15.0"

def wheel_source(name, python_abi, platform):
    metadata = json.loads(fetch(f"https://pypi.org/pypi/{name}/{versions[name]}/json"))
    matches = [
        wheel for wheel in metadata["urls"]
        if not wheel["yanked"]
        and re.search(rf"-{python_abi}-{platform}\.whl$", wheel["filename"])
    ]
    if len(matches) != 1:
        raise SystemExit(f"expected one compatible wheel for {name} {versions[name]}")
    wheel = matches[0]
    return {
        "filename": f"{name}.whl",
        "url": wheel["url"],
        "sha256": wheel["digests"]["sha256"],
        "size": wheel["size"],
    }

sources = [{
    "filename": "androidbox.tar.gz",
    "url": asset["browser_download_url"],
    "sha256": asset["digest"].removeprefix("sha256:"),
    "size": asset["size"],
}]
for name, python_abi, platform in (
    ("pyside6-essentials", "cp310-abi3", "manylinux_2_34_x86_64"),
    ("shiboken6", "cp310-abi3", "manylinux_2_34_x86_64"),
    ("grpcio", "cp314-cp314", r"manylinux[^-]*_x86_64"),
    ("protobuf", "cp310-abi3", r"manylinux[^-]*_x86_64"),
    ("pysdl2", "py3-none", "any"),
    ("av", "cp312-abi3", "manylinux_2_28_x86_64"),
    ("typing-extensions", "py3-none", "any"),
):
    sources.append(wheel_source(name, python_abi, platform))

print(json.dumps({
    "version": version,
    "releaseDate": release["published_at"][:10],
    "releaseUrl": release["html_url"],
    "sources": sources,
}, indent=2))
PY
