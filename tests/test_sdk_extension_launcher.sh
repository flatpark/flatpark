#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"
launcher="$ROOT/registry/_shared/sdk-extension-launcher.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

sdk="$tmp/sdk"
mkdir -p "$sdk/hook/bin" "$sdk/tools/bin" "$sdk/broken" "$tmp/empty"
touch "$sdk/regular-file"
printf 'export SDK_HOOK=enabled\n' > "$sdk/hook/enable.sh"
printf 'return 1\n' > "$sdk/broken/enable.sh"

activate() {
    env -u SDK_HOOK PATH=/usr/bin:/bin bash -c '
        . "$1"
        enable_sdk_extensions "$2"
        printf "%s|%s\n" "${SDK_HOOK:-}" "$PATH"
    ' bash "$launcher" "$1" 2>"$tmp/stderr"
}

baseline='|/usr/bin:/bin'
enabled="enabled|/usr/bin:/bin:$sdk/tools/bin"
assert_eq "$(unset FLATPAK_ENABLE_SDK_EXT; activate "$sdk")" "$baseline"
assert_eq "$(FLATPAK_ENABLE_SDK_EXT= activate "$sdk")" "$baseline"
assert_eq "$(FLATPAK_ENABLE_SDK_EXT=hook,,tools, activate "$sdk")" "$enabled"
assert_eq "$(FLATPAK_ENABLE_SDK_EXT='*' activate "$sdk")" "$enabled"
assert_eq "$(cat "$tmp/stderr")" 'flatpark-sdk: Could not enable SDK extension "broken"'
assert_eq "$(FLATPAK_ENABLE_SDK_EXT='*' activate "$tmp/empty")" "$baseline"
assert_eq "$(cat "$tmp/stderr")" ""
assert_eq "$(FLATPAK_ENABLE_SDK_EXT='*' activate "$tmp/absent")" "$baseline"
assert_eq "$(cat "$tmp/stderr")" ""
assert_eq "$(FLATPAK_ENABLE_SDK_EXT=missing,../outside,tools activate "$sdk")" "$baseline:$sdk/tools/bin"
assert_contains "$tmp/stderr" 'Requested SDK extension "missing" is not installed'
assert_contains "$tmp/stderr" 'Invalid SDK extension "../outside"'

assert_eq "$(FLATPAK_ENABLE_SDK_EXT= bash "$launcher" printf '<%s>\n' 'with spaces' '')" $'<with spaces>\n<>'
status=0
FLATPAK_ENABLE_SDK_EXT= bash "$launcher" sh -c 'exit 42' || status=$?
assert_eq "$status" 42

echo "test_sdk_extension_launcher: PASS"
