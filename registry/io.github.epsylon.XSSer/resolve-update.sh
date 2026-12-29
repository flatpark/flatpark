#!/bin/sh
set -eu

exec python3 - <<'PY'
import json
import os
import re
from urllib.request import Request, urlopen

repo = "epsylon/xsser"


def get_json(url, headers=None, token=None):
    request = Request(url, headers=headers or {})
    if token:
        request.add_unredirected_header("Authorization", f"Bearer {token}")
    with urlopen(request, timeout=30) as response:
        return json.load(response)


headers = {"Accept": "application/vnd.github+json"}
release = get_json(f"https://api.github.com/repos/{repo}/releases/latest", headers, os.environ.get("GITHUB_TOKEN"))
tag = release["tag_name"]
m = re.fullmatch(r"(?:xsser-)?v(\d+(?:\.\d+)*)", tag)
if release["draft"] or release["prerelease"] or not m:
    raise SystemExit(f"expected a stable XSSer release, got {tag}")
version = m.group(1)
asset_name = f"xsser_{version}_all.deb"
asset = next((item for item in release["assets"] if item["name"] == asset_name), None)
digest = (asset.get("digest") or "").removeprefix("sha256:") if asset else ""
if not asset or not re.fullmatch(r"[a-f0-9]{64}", digest):
    raise SystemExit(f"missing release asset or SHA-256: {asset_name}")
sources = [{"filename": "xsser.deb", "url": asset["browser_download_url"],
            "sha256": digest, "size": asset["size"]}]


def wheel_source(name, tags):
    metadata = get_json(f"https://pypi.org/pypi/{name}/json")
    wheels = [wheel for wheel in metadata["urls"]
              if not wheel["yanked"] and re.search(tags, wheel["filename"])]
    if len(wheels) != 1:
        raise SystemExit(f"expected one compatible {name} wheel for {metadata['info']['version']}")
    wheel, = wheels
    return {"filename": wheel["filename"], "url": wheel["url"],
            "sha256": wheel["digests"]["sha256"], "size": wheel["size"]}


PURE = r"-(?:py3|py2\.py3)-none-any\.whl$"
# Native wheels for CPython 3.14 on x86_64, using a glibc tag the runtime has.
NATIVE = {
    "cffi": r"-cp314-cp314-manylinux2014_x86_64\.manylinux_2_17_x86_64\.whl$",
    "fonttools": r"-cp314-cp314-manylinux2014_x86_64\.manylinux_2_17_x86_64\.whl$",
    "lxml": r"-cp314-cp314-manylinux_2_26_x86_64\.manylinux_2_28_x86_64\.whl$",
    "pillow": r"-cp314-cp314-manylinux_2_27_x86_64\.manylinux_2_28_x86_64\.whl$",
    "pycurl": r"-cp314-cp314-manylinux_2_28_x86_64\.whl$",
    "primp": r"-cp\d+-abi3-manylinux2014_x86_64\.manylinux_2_17_x86_64\.whl$",
}

# XSSer's requirements.txt, the wheels of its transitive dependencies, and
# packaging for apply_extra's dependency check. PyGObject, pycairo and GTK 3
# come from org.gnome.Platform//51.
for name in ("attrs", "beautifulsoup4", "certifi", "click", "ddgs", "fpdf2", "h11", "idna",
             "outcome", "packaging", "pygeoip", "PySocks", "pycparser", "selenium", "sniffio",
             "sortedcontainers", "soupsieve", "trio", "trio-websocket", "typing-extensions",
             "urllib3", "websocket-client", "wsproto"):
    sources.append(wheel_source(name, PURE))
for name, tags in NATIVE.items():
    sources.append(wheel_source(name, tags))
# Stable order, matching the manifest; the XSSer .deb stays first for the stale check.
sources[1:] = sorted(sources[1:], key=lambda source: source["filename"])

print(json.dumps({
    "version": version,
    "releaseDate": release["published_at"][:10],
    "releaseUrl": release["html_url"],
    "sources": sources,
}, indent=2))
PY
