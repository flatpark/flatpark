#!/usr/bin/env bash
# Pointer gestures against the real carousel controller, with a minimal DOM.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
node --test "$ROOT/tests/site/site_swipe.mjs"
