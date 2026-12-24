#!/bin/sh
set -eu

# Runs offline at install time. The upstream Linux asset is a bare, dynamically
# linked Go executable; keep it byte-for-byte and install it where the wrapper
# expects it.
cd "${EXTRA_ROOT:-/app/extra}"
[ -f d-eyes-agent ] || { echo "missing extra-data: d-eyes-agent" >&2; exit 1; }
install -Dm755 d-eyes-agent d-eyes/d-eyes
[ -x d-eyes/d-eyes ] || { echo "d-eyes agent is not executable after install" >&2; exit 1; }
rm -f d-eyes-agent
