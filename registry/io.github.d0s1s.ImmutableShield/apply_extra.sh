#!/usr/bin/env bash
set -euo pipefail

archive="immutable-shield.tar.gz"
[[ -f "${archive}" ]] || { echo "Missing ${archive}" >&2; exit 1; }

rm -rf immutable-shield
mkdir -p immutable-shield
bsdtar --no-same-owner --strip-components=1 -xf "${archive}" -C immutable-shield

[[ -f "immutable-shield/gui/immutable_shield_gui.py" ]] || { echo "Missing GUI entrypoint" >&2; exit 1; }
[[ -f "immutable-shield/harden.sh" ]] || { echo "Missing harden.sh" >&2; exit 1; }
chmod 0755 immutable-shield/gui/immutable_shield_gui.py immutable-shield/harden.sh

rm -f "${archive}"
