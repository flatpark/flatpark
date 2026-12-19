#!/usr/bin/env bash
# read-extra-data.mjs must scope a source to its only-arches whether the list
# is written as a block or in flow style (`only-arches: [x86_64]`). Flow style
# used to be ignored, so check-apply-extra unpacked x86_64-only payloads on
# aarch64 too.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"
command -v node >/dev/null 2>&1 || { echo "test_read_extra_data: SKIP (no node)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/manifest.yml" <<'YML'
id: io.flatpark.Arches
runtime: org.freedesktop.Platform
runtime-version: '26.08'
modules:
  - name: app
    sources:
      - type: extra-data
        filename: block.bin
        only-arches:
          - x86_64
        url: https://example.org/block.bin
        sha256: aaaa
        size: 1
      - type: extra-data
        filename: flow.bin
        only-arches: [x86_64]
        url: https://example.org/flow.bin
        sha256: bbbb
        size: 2
      - type: extra-data
        filename: both.bin
        only-arches: [ x86_64, "aarch64" ]
        url: https://example.org/both.bin
        sha256: cccc
        size: 3
      - type: extra-data
        filename: any.bin
        url: https://example.org/any.bin
        sha256: dddd
        size: 4
YML

names() { node "$ROOT/scripts/read-extra-data.mjs" "$tmp/manifest.yml" "$1" | awk -F'\t' '$1 == "extra" { print $2 }' | tr '\n' ' '; }
assert_eq "$(names x86_64)" "block.bin flow.bin both.bin any.bin "
assert_eq "$(names aarch64)" "both.bin any.bin "

echo "test_read_extra_data: PASS"
