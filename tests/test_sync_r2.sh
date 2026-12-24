#!/usr/bin/env bash
# sync-r2.sh against a stub rclone that only logs its arguments: which uploads
# get which Cache-Control, how they compare, and that REWRITE_HEADERS=1 forces
# the mutable files (and only those) up again.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/repo/objects" "$tmp/repo/refs" "$tmp/repo/summaries"
cat > "$tmp/bin/rclone" <<'EOF'
#!/usr/bin/env bash
# Log the arguments, and for an upload by list, the list itself; rcat logs
# what it was given; `rclone cat` serves $RCLONE_STATE (pull-r2.sh's token
# check). A delete fails when RCLONE_DELETE_FAILS is set.
args="$*"
case "$1" in
    rcat) args="$args <- $(cat)" ;;
    cat) [ -n "${RCLONE_STATE:-}" ] && printf '%s\n' "$RCLONE_STATE"; exit 0 ;;
    delete) [ -n "${RCLONE_DELETE_FAILS:-}" ] && { printf '%s\n' "$args" >> "$RCLONE_LOG"; exit 1; } ;;
esac
printf '%s\n' "$args" >> "$RCLONE_LOG"
while [ "$#" -gt 0 ]; do
    [ "$1" = --files-from-raw ] && sed 's/^/  file: /' "$2" >> "$RCLONE_LOG"
    shift
done
exit 0
EOF
chmod +x "$tmp/bin/rclone"

run() {   # <log> [env...]
    local log="$1"; shift
    : > "$log"
    env PATH="$tmp/bin:$PATH" RCLONE_LOG="$log" R2_BUCKET=b "$@" \
        "$ROOT/scripts/sync-r2.sh" "$tmp/repo" >/dev/null 2>&1
}
mutable()   { grep -F 's-maxage=60' "$1"; }
immutable() { grep -F 'immutable' "$1"; }

# Default publish: mutable files compared by content, edge-cacheable 60 s.
run "$tmp/default.log"
assert_eq "$(mutable "$tmp/default.log" | wc -l | tr -d ' ')" 6
assert_eq "$(mutable "$tmp/default.log" | grep -vc -- '--checksum' || true)" 0
assert_eq "$(grep -c -- '--ignore-times' "$tmp/default.log" || true)" 0
assert_eq "$(mutable "$tmp/default.log" | grep -c 'max-age=0, s-maxage=60, must-revalidate')" 6
# Content-addressed objects keep the year-long header and the size check.
assert_eq "$(immutable "$tmp/default.log" | grep -vc -- '--size-only' || true)" 0
assert_ok grep -qF -- '--exclude *.commitmeta' "$tmp/default.log"
# summary.idx still goes up last of the repo files; only the state token,
# which no client reads, follows it. R2's token says "dirty" first.
assert_contains <(grep -v '^rcat' "$tmp/default.log" | tail -n1) '--include summary.idx'
assert_contains <(head -n1 "$tmp/default.log") 'rcat r2:b/.r2-state <- dirty'
assert_contains <(tail -n1 "$tmp/default.log") 'rcat r2:b/.r2-state <- '
token="$(cat "$tmp/repo/.r2-state")"
assert_contains <(tail -n1 "$tmp/default.log") "<- $token"

# REWRITE_HEADERS=1: every mutable upload ignores times, objects untouched.
run "$tmp/rewrite.log" REWRITE_HEADERS=1
assert_eq "$(mutable "$tmp/rewrite.log" | grep -vc -- '--ignore-times' || true)" 0
assert_eq "$(mutable "$tmp/rewrite.log" | grep -c -- '--checksum' || true)" 0
assert_eq "$(immutable "$tmp/rewrite.log")" "$(immutable "$tmp/default.log")"

# With a pull baseline, only the files that changed since go up, one by one.
rm -f "$tmp/repo/.r2-state"
mkdir -p "$tmp/repo/objects/ab" "$tmp/repo/refs/heads/app/x/x86_64"
echo old > "$tmp/repo/objects/ab/old.filez"
echo meta > "$tmp/repo/objects/ab/old.commitmeta"
echo ref > "$tmp/repo/refs/heads/app/x/x86_64/stable"
echo s1 > "$tmp/repo/summary"
echo i1 > "$tmp/repo/summary.idx"
echo keep > "$tmp/repo/config"
( . "$ROOT/scripts/lib/common.sh"; r2_manifest "$tmp/repo" ) > "$tmp/repo.r2-baseline"
echo new > "$tmp/repo/objects/ab/new.filez"
echo meta2 > "$tmp/repo/objects/ab/old.commitmeta"
echo s2 > "$tmp/repo/summary"
echo i2 > "$tmp/repo/summary.idx"
run "$tmp/delta.log"
assert_eq "$(grep -c -- '--files-from-raw' "$tmp/delta.log")" 4
assert_eq "$(grep -c -- '--no-traverse' "$tmp/delta.log")" 4
assert_eq "$(grep -c -- '--fast-list' "$tmp/delta.log" || true)" 0
assert_eq "$(grep '^  file:' "$tmp/delta.log" | tr '\n' ' ')" \
    "  file: ab/new.filez   file: ab/old.commitmeta   file: summary   file: summary.idx "
# Each still with its own header and comparison.
assert_contains <(grep -B0 'r2:b/objects --files-from-raw' "$tmp/delta.log" | head -n1) 'immutable'
assert_contains <(grep -A1 -- '--size-only' "$tmp/delta.log" | head -n2) 'file: ab/new.filez'
assert_contains <(grep -v '^rcat\|^  file' "$tmp/delta.log" | tail -n1) 's-maxage=60'
# The baseline now matches the repo: nothing more goes up from it.
run "$tmp/again.log"
assert_eq "$(grep -c -- '--files-from-raw' "$tmp/again.log" || true)" 0
# REWRITE_HEADERS=1 ignores the baseline: every mutable file again.
run "$tmp/rewrite2.log" REWRITE_HEADERS=1
assert_eq "$(grep -c -- '--files-from-raw' "$tmp/rewrite2.log" || true)" 0

# A failed delete leaves R2 "dirty" and drops the local token and baseline, so
# the next pull reconciles in full.
printf 'refs/heads/gone\n' > "$tmp/reclaim-refs"
run "$tmp/fail.log" RECLAIM_REFS="$tmp/reclaim-refs" RCLONE_DELETE_FAILS=1
assert_eq "$(grep -c '^rcat' "$tmp/fail.log")" 1
assert_ok test ! -e "$tmp/repo/.r2-state"
assert_ok test ! -e "$tmp/repo.r2-baseline"

# pull-r2.sh: a token that matches R2's skips the reconcile and records the
# baseline; any other token (or none, or "dirty") reconciles in full.
pull() {   # <log> [env...]
    local log="$1"; shift
    : > "$log"
    env PATH="$tmp/bin:$PATH" RCLONE_LOG="$log" R2_BUCKET=b "$@" \
        "$ROOT/scripts/pull-r2.sh" "$tmp/repo" >/dev/null 2>&1
}
echo tok1 > "$tmp/repo/.r2-state"
pull "$tmp/pull-skip.log" RCLONE_STATE=tok1
assert_eq "$(grep -c '^sync' "$tmp/pull-skip.log" || true)" 0
assert_ok test -s "$tmp/repo.r2-baseline"
pull "$tmp/pull-full.log" RCLONE_STATE=tok2
assert_eq "$(grep -c '^sync' "$tmp/pull-full.log")" 3
assert_ok grep -qF -- '--exclude stats/**' "$tmp/pull-full.log"
echo dirty > "$tmp/repo/.r2-state"
pull "$tmp/pull-dirty.log" RCLONE_STATE=dirty
assert_eq "$(grep -c '^sync' "$tmp/pull-dirty.log")" 3
echo tok1 > "$tmp/repo/.r2-state"
pull "$tmp/pull-forced.log" RCLONE_STATE=tok1 FULL_PULL=1
assert_eq "$(grep -c '^sync' "$tmp/pull-forced.log")" 3

echo "test_sync_r2: PASS"
