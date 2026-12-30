#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node git
use_tmp

read_eol() { node "$ROOT/scripts/lib/read-eol.mjs" "$1"; }

# --- the reader --------------------------------------------------------------
# The file in the checkout parses.
assert_ok read_eol "$ROOT/config/end-of-life.yml"

cat > "$tmp/ok.yml" <<'EOF'
# comment
end-of-life:
  - id: io.example.Old
    date: 2026-12-28
    rebase: io.example.New   # trailing comment
    reason: "Renamed upstream: it's io.example.New now."
  - id: com.example.Gone
    date: 2026-12-30
    retain: none
    reason: 'Withdrawn: a malicious release. Uninstall it: flatpak uninstall com.example.Gone'
EOF
out="$(read_eol "$tmp/ok.yml")"
assert_eq "$(sed -n 1p <<<"$out")" "$(printf 'io.example.Old\t2026-12-28\t-\tio.example.New\t%s' "Renamed upstream: it's io.example.New now.")"
assert_eq "$(sed -n 2p <<<"$out")" "$(printf 'com.example.Gone\t2026-12-30\tnone\t-\t%s' 'Withdrawn: a malicious release. Uninstall it: flatpak uninstall com.example.Gone')"
# Empty fields are "-": bash's read would merge two tabs.
IFS=$'\t' read -r id date retain rebase reason <<<"$(sed -n 2p <<<"$out")"
assert_eq "$rebase" "-"
assert_eq "$reason" "Withdrawn: a malicious release. Uninstall it: flatpak uninstall com.example.Gone"

printf 'end-of-life: []\n' > "$tmp/empty.yml"
assert_eq "$(read_eol "$tmp/empty.yml")" ""

bad() {   # <description> <expected stderr fragment> <file body>
    printf '%s\n' "$3" > "$tmp/bad.yml"
    if read_eol "$tmp/bad.yml" >/dev/null 2>"$tmp/err"; then
        echo "FAIL: $1: accepted"; exit 1
    fi
    grep -qF -- "$2" "$tmp/err" || { echo "FAIL: $1: no '$2' in:"; cat "$tmp/err"; exit 1; }
}
bad "no reason"      "reason is empty"        $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01'
bad "bad date"       'date "2026-02-30"'      $'end-of-life:\n  - id: a.b.C\n    date: 2026-02-30\n    reason: x'
bad "two parts"      'is not a valid Flatpak' $'end-of-life:\n  - id: only.two\n    date: 2026-01-01\n    reason: x'
bad "bad rebase"     'rebase "x"'             $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01\n    rebase: x\n    reason: x'
bad "self rebase"    'names the id itself'    $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01\n    rebase: a.b.C\n    reason: x'
bad "retain days"    'the only value is none' $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01\n    retain: 30\n    reason: x'
bad "unknown key"    'unknown key "note"'     $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01\n    note: x\n    reason: x'
bad "duplicate id"   'already listed on line 2' $'end-of-life:\n  - id: a.b.C\n    date: 2026-01-01\n    reason: x\n  - id: a.b.C\n    date: 2026-01-02\n    reason: y'
bad "wrong indent"   'not a "  - key: value"' $'end-of-life:\n  - id: a.b.C\n   date: 2026-01-01\n    reason: x'
bad "no top key"     'expected "end-of-life:"' $'  - id: a.b.C'

# --- against the registry and a diff -----------------------------------------
g="$tmp/git"; mkdir -p "$g/registry" "$g/config"
git -C "$g" init -q
git -C "$g" config user.email t@example.org; git -C "$g" config user.name t
for id in io.example.Old io.example.New com.example.Gone com.example.Stays; do
    mkdir -p "$g/registry/$id"; printf 'id: %s\nname: same body\n' "$id" > "$g/registry/$id/flatpark.yml"
done
printf 'end-of-life: []\n' > "$g/config/end-of-life.yml"
git -C "$g" add -A; git -C "$g" commit -qm base
base="$(git -C "$g" rev-parse HEAD)"
check() { env REGISTRY_DIR="$g/registry" EOL_FILE="$g/config/end-of-life.yml" \
              "$ROOT/scripts/registry/check-end-of-life.sh" "$@"; }

assert_ok check "$base" HEAD

# A rename without an entry: git would call it a rename; it still fails.
git -C "$g" rm -qr registry/io.example.Old
git -C "$g" commit -qm rename
out="$(check "$base" HEAD 2>&1)" && { echo "FAIL: removal without entry accepted"; exit 1; }
assert_contains <(printf '%s\n' "$out") "registry/io.example.Old/ is removed without an entry"

# With the entry it passes; the earlier removal needs none.
cp "$tmp/ok.yml" "$g/config/end-of-life.yml"
git -C "$g" rm -qr registry/com.example.Gone
git -C "$g" commit -qam "add entries"
assert_ok check "$base" HEAD

# An entry for a listed app fails, and so does a rebase to an id nobody has.
cat >> "$g/config/end-of-life.yml" <<'EOF'
  - id: com.example.Stays
    date: 2026-12-30
    reason: x
  - id: com.example.Typo
    date: 2026-12-30
    rebase: com.example.Nowhere
    reason: x
EOF
out="$(check 2>&1)" && { echo "FAIL: bad entries accepted"; exit 1; }
assert_contains <(printf '%s\n' "$out") "com.example.Stays is end-of-lifed but still in the registry"
assert_contains <(printf '%s\n' "$out") "com.example.Typo rebases to com.example.Nowhere, which is not in the registry"

# A second rename: the rebase target may itself be end-of-lifed.
cat > "$g/config/end-of-life.yml" <<'EOF'
end-of-life:
  - id: io.example.Old
    date: 2026-12-28
    rebase: io.example.Mid
    reason: x
  - id: io.example.Mid
    date: 2026-12-29
    rebase: io.example.New
    reason: x
EOF
assert_ok check

# --- eol_kept_ids: retention ----------------------------------------------------
cat > "$tmp/keep.yml" <<'EOF'
end-of-life:
  - id: a.b.Recent
    date: 2026-12-01
    reason: x
  - id: a.b.Old
    date: 2026-01-01
    reason: x
  - id: a.b.None
    date: 2026-12-29
    retain: none
    reason: x
EOF
kept="$(EOL_FILE="$tmp/keep.yml" EOL_NOW=2026-12-30 EOL_RETAIN_DAYS=200 bash -c '
    . "$1/scripts/lib/common.sh"; load_config "$1"; eol_kept_ids' _ "$ROOT")"
assert_eq "$kept" "a.b.Recent"
# The last day inside retention still keeps; the next does not.
kept="$(EOL_FILE="$tmp/keep.yml" EOL_NOW="2027-06-18 23:59" EOL_RETAIN_DAYS=200 bash -c '
    . "$1/scripts/lib/common.sh"; load_config "$1"; eol_kept_ids' _ "$ROOT")"
assert_eq "$kept" "a.b.Recent"
kept="$(EOL_FILE="$tmp/keep.yml" EOL_NOW="2027-06-19" EOL_RETAIN_DAYS=200 bash -c '
    . "$1/scripts/lib/common.sh"; load_config "$1"; eol_kept_ids' _ "$ROOT")"
assert_eq "$kept" ""

echo "test_check_end_of_life: PASS"
