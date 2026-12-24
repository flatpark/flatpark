#!/usr/bin/env bash
# sync-r2.sh against a stub rclone that only logs its arguments: which uploads
# get which Cache-Control, how they compare, that REWRITE_HEADERS=1 forces
# the mutable files (and only those) up again, and that only cleanup's
# RECLAIM=1 deletes: the files the pull listed and the repo no longer has.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
use_tmp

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
    [ "$1" = --files-from ] && sed 's/^/  del: /' "$2" >> "$RCLONE_LOG"
    shift
done
exit 0
EOF
chmod +x "$tmp/bin/rclone"

run() {   # <log> [env...]
    local log="$1"; shift
    : > "$log"
    env -u GITHUB_ACTIONS PATH="$tmp/bin:$PATH" RCLONE_LOG="$log" R2_BUCKET=b "$@" \
        "$ROOT/scripts/publish/sync-r2.sh" "$tmp/repo" >/dev/null 2>&1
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

# Deletes. The repo as a full pull left it (with a second ref, so losing the
# first does not look like an emptied repo), then what the run removed.
mkdir -p "$tmp/repo/refs/heads/app/y/x86_64" "$tmp/repo/deltas/cd"
echo ref > "$tmp/repo/refs/heads/app/y/x86_64/stable"
echo d > "$tmp/repo/deltas/cd/superblock"
echo z1 > "$tmp/repo/summaries/old.gz"
echo z2 > "$tmp/repo/summaries/new.gz"
echo fr > "$tmp/repo/gone.App.flatpakref"
( . "$ROOT/scripts/lib/common.sh"; r2_manifest "$tmp/repo" ) > "$tmp/baseline-full"
rm -rf "$tmp/removed"; cp -a "$tmp/repo" "$tmp/removed"
rm "$tmp/removed/refs/heads/app/x/x86_64/stable" "$tmp/removed/objects/ab/old.filez" \
    "$tmp/removed/deltas/cd/superblock" "$tmp/removed/summaries/old.gz" \
    "$tmp/removed/gone.App.flatpakref"
reset_repo() {
    rm -rf "$tmp/repo"; cp -a "$tmp/removed" "$tmp/repo"
    rm -f "$tmp/repo/.r2-state"
    cp "$tmp/baseline-full" "$tmp/repo.r2-baseline"
}
dels() { grep '^  del:' "$1" | tr '\n' ' ' || true; }

# publish: removed files or not, nothing is deleted, and the token is fresh.
reset_repo
run "$tmp/publish.log"
assert_eq "$(grep -c '^delete' "$tmp/publish.log" || true)" 0
assert_ok test -s "$tmp/repo/.r2-state"

# RECLAIM=1 outside CI, or without a pull baseline: refused before any call.
reset_repo
run "$tmp/local.log" RECLAIM=1 || true
assert_eq "$(wc -l < "$tmp/local.log" | tr -d ' ')" 0
reset_repo; rm "$tmp/repo.r2-baseline"
run "$tmp/nobase.log" RECLAIM=1 GITHUB_ACTIONS=true || true
assert_eq "$(wc -l < "$tmp/nobase.log" | tr -d ' ')" 0

# cleanup: refs first, then the trimmed summary and the stale .flatpakref, the
# objects and deltas last; then the fresh token.
reset_repo
run "$tmp/reclaim.log" RECLAIM=1 GITHUB_ACTIONS=true
assert_eq "$(grep -c '^delete' "$tmp/reclaim.log")" 3
assert_eq "$(dels "$tmp/reclaim.log")" \
    "  del: refs/heads/app/x/x86_64/stable   del: gone.App.flatpakref   del: summaries/old.gz   del: deltas/cd/superblock   del: objects/ab/old.filez "
assert_contains <(tail -n1 "$tmp/reclaim.log") "rcat r2:b/.r2-state <- $(cat "$tmp/repo/.r2-state")"

# A failed delete leaves R2 "dirty" and drops the local token and baseline, so
# the next pull reconciles in full; with a ref still in R2 the objects wait.
reset_repo
run "$tmp/fail.log" RECLAIM=1 GITHUB_ACTIONS=true RCLONE_DELETE_FAILS=1
assert_eq "$(grep -c '^rcat' "$tmp/fail.log")" 1
assert_eq "$(grep -c 'objects/ab/old.filez' "$tmp/fail.log" || true)" 0
assert_ok test ! -e "$tmp/repo/.r2-state"
assert_ok test ! -e "$tmp/repo.r2-baseline"

# A repo that lost every ref, or its summary.idx, deletes nothing.
reset_repo; rm -rf "$tmp/repo/refs/heads"
run "$tmp/norefs.log" RECLAIM=1 GITHUB_ACTIONS=true
assert_eq "$(grep -c '^delete' "$tmp/norefs.log" || true)" 0
reset_repo; rm "$tmp/repo/summary.idx"
run "$tmp/noidx.log" RECLAIM=1 GITHUB_ACTIONS=true
assert_eq "$(grep -c '^delete' "$tmp/noidx.log" || true)" 0

# pull-r2.sh: a token that matches R2's skips the reconcile and records the
# baseline; any other token (or none, or "dirty") reconciles in full.
pull() {   # <log> [env...]
    local log="$1"; shift
    : > "$log"
    env PATH="$tmp/bin:$PATH" RCLONE_LOG="$log" R2_BUCKET=b "$@" \
        "$ROOT/scripts/publish/pull-r2.sh" "$tmp/repo" >/dev/null 2>&1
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
