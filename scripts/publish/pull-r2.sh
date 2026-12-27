#!/usr/bin/env bash
# Reconcile the local OSTree repo (REPO_DIR) with R2, the authoritative copy.
# The mirror image of sync-r2.sh, shared by publish and cleanup.
#
# REPO_DIR may start empty (a full pull) or as an actions/cache restore of an
# earlier run; either way it ends identical to R2. That is why both calls are
# sync, not copy: objects and refs the cleanup workflow removed from R2 must also
# leave a cached copy, or they get re-signed into the summary and re-uploaded.
# objects/ are content-addressed (same name => same bytes), so a size compare
# is enough. Everything else (refs, summary, config) is mutable and often
# same-size, so compare by checksum. No `|| true`: with a cache-restored base,
# a half-failed pull would mean working on a stale repo — better to fail the
# run and retry.
#
# Pulls are many small objects, so latency rather than bandwidth bounds them:
# hence the high parallelism. --stats prints a progress line every minute
# (object count, rate) without listing each file.
#
# Listing the bucket is what a pull costs (three passes over ~50k keys took
# 80-100 s with nothing to transfer), so when the cached repo carries the same
# state token as R2 (R2_STATE_FILE in scripts/lib/common.sh) it is already
# identical to what the last complete sync left there and the pull is skipped.
# A token that does not match — cleanup.yml changed R2, a sync stopped half
# way, or the cache is older than the last publish — falls back to the full
# reconcile below. Either way the pull ends by recording the repo's file list
# in <repo>.r2-baseline, from which sync-r2.sh uploads only what changed.
# FULL_PULL=1 reconciles regardless of the token.
#
# stats/ is left out: it is site-stats.yml's, not part of the repo.
#
# rclone must have an R2 (S3) remote configured; in CI that is done with
# RCLONE_CONFIG_<REMOTE>_* env vars. Required: R2_BUCKET. Optional: R2_REMOTE
# (default r2).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need rclone
repo="${1:-$REPO_DIR}"
remote="${R2_REMOTE:-r2}"
bucket="${R2_BUCKET:?set R2_BUCKET (the R2 bucket name)}"
src="$remote:$bucket"

FLAGS=(--fast-list --transfers=32 --checkers=64 --stats=1m --stats-log-level=NOTICE)

mkdir -p "$repo"
baseline="${repo%/}.r2-baseline"
rm -f "$baseline"

local_state="$(cat "$repo/$R2_STATE_FILE" 2>/dev/null || true)"
remote_state="$(rclone cat "$src/$R2_STATE_FILE" 2>/dev/null || true)"
if [ "${FULL_PULL:-}" != 1 ] && [ -n "$local_state" ] && [ "$local_state" != dirty ] \
    && [ "$local_state" = "$remote_state" ]; then
    log "local repo matches R2 (state $local_state): skipping the reconcile"
    r2_manifest "$repo" > "$baseline"
    log "R2 pull complete -> $repo ($(wc -l < "$baseline") files, baseline recorded)"
    exit 0
fi
log "R2 state ${remote_state:-<none>}, local ${local_state:-<none>}: full reconcile"

log "pull objects <- $src"
rclone sync "$src/objects" "$repo/objects" --size-only --exclude "*.commitmeta" "${FLAGS[@]}"
# *.commitmeta holds a commit's signatures and is rewritten in place when a key
# is backfilled (see sync-r2.sh), so it is compared by content.
rclone sync "$src/objects" "$repo/objects" --checksum --include "*.commitmeta" "${FLAGS[@]}"
log "pull refs/summary/config <- $src"
rclone sync "$src" "$repo" --exclude "objects/**" --exclude "stats/**" --checksum "${FLAGS[@]}"
rm -rf "$repo/stats"   # pulled into the repo by earlier versions of this script
# The token came down with the rest; it is R2's (or "dirty"), and the repo now
# matches R2 either way, which is all the baseline needs.
r2_manifest "$repo" > "$baseline"
log "R2 pull complete -> $repo ($(wc -l < "$baseline") files, baseline recorded)"
