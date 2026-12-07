#!/usr/bin/env bash
# Update resolver for immurok.
#
# Prints the current version + extra-data sources as JSON on stdout:
#   { "version": "0.9.4", "releaseDate": "YYYY-MM-DD",
#     "sources": [ { "filename": "...", "url": "..." }, ... ] }
# Logs go to stderr. No hashing, no manifest rewriting — FlatPark applies the
# URLs and computes the extra-data pins at build time.
#
# Sources beyond the upstream deb: the standalone CPython build and the
# dbus-fast wheel are pinned to exact upstream release assets (immurok's
# helper needs Python the Flatpak runtime does not ship); they only move when
# this package bumps them on purpose, so the resolver pins them by hand and
# only the deb tracks upstream's latest release.
set -euo pipefail

REPO="immurok/app-linux-rs"
API="https://api.github.com/repos/$REPO/releases/latest"
DEB_VER_BASE="immurok_"   # upstream deb naming: immurok_<version>-1_<arch>.deb

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing command: $1" >&2; exit 1; }; }
need curl; need python3

payload="$(curl -fsSL "$API")" || { echo "failed to fetch latest release from $API" >&2; exit 1; }

version="$(printf '%s' "$payload" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"].lstrip("v"))')"
release_date="$(printf '%s' "$payload" | python3 -c 'import json,sys; print(json.load(sys.stdin)["published_at"][:10])')"

deb_base="https://github.com/$REPO/releases/download/v${version}"
deb_x64="immurok_${version}-1_amd64.deb"
deb_arm="immurok_${version}-1_arm64.deb"

echo "resolved immurok $version (published $release_date)" >&2

python3 - "$version" "$release_date" "$deb_base" "$deb_x64" "$deb_arm" "$REPO" <<'PY'
import json, sys
version, release_date, deb_base, deb_x64, deb_arm, repo = sys.argv[1:7]
sources = [
    {"filename": deb_x64, "url": f"{deb_base}/{deb_x64}"},
    {"filename": deb_arm, "url": f"{deb_base}/{deb_arm}"},
    # Pinned interpreter stack — hand-bumped, not tracked from upstream.
    {"filename": "cpython-3.11.18+20261201-x86_64-unknown-linux-gnu-install_only.tar.gz",
     "url": "https://github.com/astral-sh/python-build-standalone/releases/download/"
            "20261201/cpython-3.11.18+20261201-x86_64-unknown-linux-gnu-install_only.tar.gz"},
    {"filename": "cpython-3.11.18+20261201-aarch64-unknown-linux-gnu-install_only.tar.gz",
     "url": "https://github.com/astral-sh/python-build-standalone/releases/download/"
            "20261201/cpython-3.11.18+20261201-aarch64-unknown-linux-gnu-install_only.tar.gz"},
    {"filename": "dbus_fast-5.2.0-cp311-cp311-manylinux2014_x86_64.manylinux_2_17_x86_64.manylinux_2_28_x86_64.whl",
     "url": "https://files.pythonhosted.org/packages/e1/8c/3c5c5eb0a09d765d016122a0af1bff21b882ab2b870bca03ddcd3d351a9f/"
            "dbus_fast-5.2.0-cp311-cp311-manylinux2014_x86_64.manylinux_2_17_x86_64.manylinux_2_28_x86_64.whl"},
    {"filename": "dbus_fast-5.2.0-cp311-cp311-manylinux2014_aarch64.manylinux_2_17_aarch64.manylinux_2_28_aarch64.whl",
     "url": "https://files.pythonhosted.org/packages/b9/b5/c781f46c21fb123e41987d99859bd38351fa1fd0629a670a009b490d17d8/"
            "dbus_fast-5.2.0-cp311-cp311-manylinux2014_aarch64.manylinux_2_17_aarch64.manylinux_2_28_aarch64.whl"},
]
print(json.dumps({
    "version": version,
    "releaseDate": release_date,
    "releaseUrl": f"https://github.com/{repo}/releases/tag/v{version}",
    "sources": sources,
}, indent=2))
PY
