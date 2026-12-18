#!/usr/bin/env bash
set -euo pipefail

archive="bluefin-hardening.tar.gz"
[[ -f "${archive}" ]] || { echo "Missing ${archive}" >&2; exit 1; }

rm -rf bluefin-hardening
mkdir -p bluefin-hardening
bsdtar --no-same-owner --strip-components=1 -xf "${archive}" -C bluefin-hardening

[[ -f "bluefin-hardening/gui/bluefin_hardening_gui.py" ]] || { echo "Missing GUI entrypoint" >&2; exit 1; }
[[ -f "bluefin-hardening/harden.sh" ]] || { echo "Missing harden.sh" >&2; exit 1; }
chmod 0755 bluefin-hardening/gui/bluefin_hardening_gui.py bluefin-hardening/harden.sh

rm -f "${archive}"
