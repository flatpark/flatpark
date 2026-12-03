#!/usr/bin/env bash
# dependency-pins: every MANAGED DEPENDENCY block matches its app's
# dependencies.json, and the updater's offline suite passes.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
node "$ROOT/scripts/check-dependency-coverage.mjs"
node --test "$ROOT/tests/update-dependency-pins.test.mjs"
