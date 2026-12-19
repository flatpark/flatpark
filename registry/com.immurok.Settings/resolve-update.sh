#!/usr/bin/env bash
set -euo pipefail

REPO="immurok/app-linux-rs"
API="https://api.github.com/repos/$REPO/releases/latest"
PYPI="https://pypi.org/pypi/dbus-fast/5.2.0/json"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need python3

release_json="$(curl -fsSL "$API")"
pypi_json="$(curl -fsSL "$PYPI")"

python3 - "$release_json" "$pypi_json" "$REPO" <<'PY'
import json, sys

release = json.loads(sys.argv[1])
pypi = json.loads(sys.argv[2])
repo = sys.argv[3]
version = release["tag_name"].lstrip("v")
release_date = release["published_at"][:10]
assets = {a["name"]: a for a in release.get("assets", [])}
base = f"https://github.com/{repo}/releases/download/v{version}"

def github_source(name, arch):
    asset = assets.get(name)
    if not asset:
        raise SystemExit(f"missing release asset: {name}")
    digest = asset.get("digest", "")
    if not digest.startswith("sha256:") or not asset.get("size"):
        raise SystemExit(f"release asset has no sha256/size: {name}")
    return {
        "filename": "immurok.deb",
        "arch": arch,
        "url": f"{base}/{name}",
        "sha256": digest[7:],
        "size": asset["size"],
    }

def wheel_source(arch, needle):
    for item in pypi["urls"]:
        if needle in item["filename"]:
            return {
                "filename": "dbus_fast.whl",
                "arch": arch,
                "url": item["url"],
                "sha256": item["digests"]["sha256"],
                "size": item["size"],
            }
    raise SystemExit(f"missing PyPI wheel: {needle}")

sources = [
    github_source(f"immurok_{version}-1_amd64.deb", "x86_64"),
    github_source(f"immurok_{version}-1_arm64.deb", "aarch64"),
    wheel_source("x86_64", "cp314-cp314-manylinux2014_x86_64"),
    wheel_source("aarch64", "cp314-cp314-manylinux2014_aarch64"),
]
print(json.dumps({
    "version": version,
    "releaseDate": release_date,
    "releaseUrl": f"https://github.com/{repo}/releases/tag/v{version}",
    "sources": sources,
}, indent=2))
PY
