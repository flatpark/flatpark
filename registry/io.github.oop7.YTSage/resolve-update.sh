#!/bin/sh
set -eu

exec python3 - <<'PY'
import json
import os
import re
from urllib.request import Request, urlopen

repo = "oop7/YTSage"


def get_json(url, headers=None, token=None):
    request = Request(url, headers=headers or {})
    if token:
        request.add_unredirected_header("Authorization", f"Bearer {token}")
    with urlopen(request, timeout=30) as response:
        return json.load(response)


headers = {"Accept": "application/vnd.github+json"}
release = get_json(f"https://api.github.com/repos/{repo}/releases/latest", headers, os.environ.get("GITHUB_TOKEN"))
tag = release["tag_name"]
if release["draft"] or release["prerelease"] or not re.fullmatch(r"v\d+\.\d+\.\d+", tag):
    raise SystemExit(f"expected a stable YTSage release, got {tag}")

version = tag[1:]
asset_name = f"ytsage-{version}-py3-none-any.whl"
url = f"https://github.com/{repo}/releases/download/{tag}/{asset_name}"
asset = next((item for item in release["assets"] if item["name"] == asset_name), None)
digest = (asset.get("digest") or "").removeprefix("sha256:") if asset else ""
if not asset or asset["browser_download_url"] != url or not re.fullmatch(r"[a-f0-9]{64}", digest):
    raise SystemExit(f"missing release wheel or SHA-256: {asset_name}")
sources = [{"filename": "ytsage.whl", "url": url, "sha256": digest, "size": asset["size"]}]


def wheel_source(name, tags):
    metadata = get_json(f"https://pypi.org/pypi/{name}/json")
    wheels = [wheel for wheel in metadata["urls"]
              if not wheel["yanked"] and re.search(tags, wheel["filename"])]
    if len(wheels) != 1:
        raise SystemExit(f"expected one compatible {name} wheel for {metadata['info']['version']}")
    wheel, = wheels
    return {"filename": f"{name}.whl", "url": wheel["url"],
            "sha256": wheel["digests"]["sha256"], "size": wheel["size"]}


# requests and its Linux dependencies, plus YTSage's other non-runtime wheels.
# charset-normalizer also publishes a pure Python wheel.
for name in ("requests", "certifi", "charset-normalizer", "idna", "urllib3",
             "packaging", "loguru"):
    sources.append(wheel_source(name, r"-(?:py3|py2\.py3)-none-any\.whl$"))
sources.append(wheel_source(
    "pillow", r"-cp314-cp314-(?:manylinux_2_27_x86_64\.)?manylinux_2_28_x86_64\.whl$"
))

print(json.dumps({
    "version": version,
    "releaseDate": release["published_at"][:10],
    "releaseUrl": release["html_url"],
    "sources": sources,
}, indent=2))
PY
