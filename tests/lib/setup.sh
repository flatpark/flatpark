# Sourced first by every tests/<group>/test_*.sh:
#
#   . "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
#
# Sets ROOT (the checkout), loads the assertions, and gives two helpers. It
# sets no shell options: each test keeps its own `set` line.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TEST_NAME="$(basename "${BASH_SOURCE[1]:-$0}" .sh)"
. "$ROOT/tests/lib/assert.sh"

# skip_unless <command>...: end the test as a SKIP when a tool is missing.
skip_unless() {
    local c
    for c in "$@"; do
        command -v "$c" >/dev/null 2>&1 || { echo "$TEST_NAME: SKIP (no $c)"; exit 0; }
    done
}

# use_tmp: a scratch dir in $tmp, removed when the test exits. A test that
# needs more cleanup sets its own EXIT trap and removes $tmp there.
use_tmp() {
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
}
