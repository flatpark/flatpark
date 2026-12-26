#!/usr/bin/env bash
# Publish the local OSTree repo (REPO_DIR) + discovery files to R2 with rclone.
#
# Ordering matters: content-addressed objects go up FIRST (and are cached
# forever), the mutable `summary` pointer goes up LAST, so a client never reads
# a summary that references objects not yet uploaded.
#
# The uploads are additive on purpose (copy, not sync): publish never deletes.
# Deleting is cleanup.yml's alone, with RECLAIM=1 (refused outside CI): after a
# full pull the baseline below is exactly what R2 holds, so every file it lists
# that the repo no longer has was removed by that run — a dangling ref, a
# de-listed app's refs and .flatpakref, a summary build-update-repo trimmed,
# an object the prune reclaimed — and the same key is deleted from R2 once the
# new summary is live, refs before the objects they name. Never a mirror: a key
# the run did not see in the pull is never touched.
#
# Only what changed goes up: pull-r2.sh records the repo's file list in
# <repo>.r2-baseline, and with it each pass below sends just the files that
# differ from it, checked one by one (--no-traverse) instead of listing both
# sides (two listings of ~50k objects were most of a sync). Without a baseline
# (a local run that did not pull, FULL_SYNC=1, REWRITE_HEADERS=1) every pass
# compares the whole tree as before. The state token (R2_STATE_FILE in
# scripts/lib/common.sh) is set to "dirty" before the first upload and to a
# fresh value after the last change, so a sync that stops half way makes the
# next pull reconcile in full.
#
# rclone must have an R2 (S3) remote configured; in CI that is done with
# RCLONE_CONFIG_<REMOTE>_* env vars. Required: R2_BUCKET. Optional: R2_REMOTE
# (default r2), RECLAIM.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need rclone
repo="${1:-$REPO_DIR}"
[ -d "$repo" ] || die "repo dir not found: $repo"
remote="${R2_REMOTE:-r2}"
bucket="${R2_BUCKET:?set R2_BUCKET (the R2 bucket name)}"
dest="$remote:$bucket"

IMMUTABLE="Cache-Control: public, max-age=31536000, immutable"
# s-maxage lets the Cloudflare edge (a cache rule on dl.flatpark.org that
# follows origin headers, see docs/reference/infrastructure.md) answer the hot
# mutable files — summary.idx, config, summaries/, *.commitmeta — for 60 s
# instead of revalidating every request against R2, which is billed per read.
# Clients still get max-age=0. A minute of staleness is safe because of the
# upload order below: every file an edge-held summary.idx names is still in R2,
# and every file a fresh one names went up before it. The free plan cannot set
# an edge TTL under 2 h in the rule itself, hence the header.
MUTABLE="Cache-Control: public, max-age=0, s-maxage=60, must-revalidate"
FLAGS=(--fast-list --transfers=16 --checkers=32)
# How the mutable uploads decide what to send: by content, normally. rclone
# never rewrites the headers of a file whose bytes are unchanged, so after
# MUTABLE changes, REWRITE_HEADERS=1 (a publish dispatch input) re-uploads
# every mutable file once — config and old commits' commitmeta otherwise keep
# the old header for good. A few thousand small PUTs.
if [ "${REWRITE_HEADERS:-}" = 1 ]; then
    MUTABLE_CMP=(--ignore-times)
    log "REWRITE_HEADERS=1: re-uploading every mutable file to refresh its headers"
else
    MUTABLE_CMP=(--checksum)
fi

baseline="${repo%/}.r2-baseline"
if [ "${RECLAIM:-}" = 1 ]; then
    [ "${GITHUB_ACTIONS:-}" = true ] || die "RECLAIM=1 deletes from R2: only cleanup.yml runs it"
    [ -s "$baseline" ] || die "RECLAIM=1 needs the baseline of a full pull (FULL_PULL=1 pull-r2.sh)"
fi
changed=""
if [ -s "$baseline" ] && [ "${FULL_SYNC:-}" != 1 ] && [ "${REWRITE_HEADERS:-}" != 1 ]; then
    changed="$(mktemp)"
    trap 'rm -f "$changed"' EXIT
    r2_manifest "$repo" | LC_ALL=C comm -13 "$baseline" - | cut -f1 > "$changed"
    log "$(wc -l < "$changed") file(s) changed since the pull; uploading only those"
else
    log "no pull baseline: comparing the whole repo with $dest"
fi

# push <awk condition> <subdir> <header> <compare flags...> -- <filters...>:
# one upload pass of $repo/<subdir> to $dest/<subdir>. With a baseline, the
# changed files the awk condition (on the repo-relative path) selects; without
# one, the whole subdir through the rclone filters after `--`.
push() {
    local cond="$1" sub="$2" hdr="$3" cmp=()
    shift 3
    while [ "$1" != -- ]; do cmp+=("$1"); shift; done
    shift
    local from="$repo${sub:+/$sub}" to="$dest${sub:+/$sub}"
    [ -d "$from" ] || return 0
    if [ -n "$changed" ]; then
        local list
        list="$(mktemp)"
        awk -v pre="${sub:+$sub/}" "$cond"' { print substr($0, length(pre) + 1) }' "$changed" > "$list"
        if [ -s "$list" ]; then
            rclone copy "$from" "$to" --files-from-raw "$list" --no-traverse \
                "${cmp[@]}" --header-upload "$hdr" --transfers=16 --checkers=32
        fi
        rm -f "$list"
    else
        rclone copy "$from" "$to" "$@" "${cmp[@]}" --header-upload "$hdr" "${FLAGS[@]}"
    fi
}

printf 'dirty\n' | rclone rcat "$dest/$R2_STATE_FILE"

log "sync objects -> $dest (immutable)"
# Content-addressed: same name => same bytes, so --size-only is safe and fast.
# Except *.commitmeta: a commit's detached metadata holds its signatures, and
# backfilling a new key during a rotation (publish-repo.sh) rewrites it in
# place. It is compared by content and gets the short MUTABLE edge TTL, not
# the immutable one, or the edge keeps serving the old signatures for a year
# and a client that trusts only the new key cannot verify commits nothing
# rebuilt. It goes up with the objects, before the summary that names its
# commit.
push '/^objects\// && !/\.commitmeta$/' objects "$IMMUTABLE" --size-only -- --exclude "*.commitmeta"
push '/^objects\/.*\.commitmeta$/' objects "$MUTABLE" "${MUTABLE_CMP[@]}" -- --include "*.commitmeta"
push '/^deltas\//' deltas "$IMMUTABLE" --size-only --

log "sync refs/config/discovery -> $dest (revalidate)"
push '/^refs\//' refs "$MUTABLE" "${MUTABLE_CMP[@]}" --
push '/^(config|[^\/]*\.flatpakrepo|[^\/]*\.flatpakref|[^\/]*\.pub\.asc)$/' "" "$MUTABLE" "${MUTABLE_CMP[@]}" -- \
    --max-depth 1 --include "config" --include "*.flatpakrepo" --include "*.flatpakref" --include "*.pub.asc"

log "sync summary -> $dest (LAST, revalidate)"
# Referenced blobs before the pointers that name them: a client that reads a
# fresh summary.idx must find every summaries/<digest>.gz it lists, so the
# digested summaries (and the signature) go up first and the idx strictly last.
push '/^summaries\//' summaries "$MUTABLE" "${MUTABLE_CMP[@]}" --
push '/^summary(\.sig)?$/' "" "$MUTABLE" "${MUTABLE_CMP[@]}" -- --max-depth 1 --include "summary" --include "summary.sig"
push '/^summary\.idx$/' "" "$MUTABLE" "${MUTABLE_CMP[@]}" -- --max-depth 1 --include "summary.idx"

# One rclone process deleting in parallel, not one process per key: 7515
# sequential deletefile calls took 96 minutes on 2026-10-17. --no-traverse
# stats each listed key instead of listing the bucket, and a key that is
# already gone is skipped, not an error. The lists hold repo-relative paths,
# which is what --files-from wants against the bucket root; no name in the
# repo holds whitespace or a leading #.
DELETE_FLAGS=(--no-traverse --checkers=64 --stats=1m --stats-log-level=NOTICE)
# A delete that fails leaves R2 holding a file the local repo no longer has,
# which only a full pull brings back: the state stays "dirty" then.
deletes_ok=1
delete_listed() {   # <what> <list>
    [ -s "$2" ] || return 0
    log "reclaim: deleting $(wc -l < "$2" | tr -d ' ') $1 from $dest"
    rclone delete "$dest" --files-from "$2" "${DELETE_FLAGS[@]}" \
        || { warn "some $1 could not be deleted"; deletes_ok=0; }
}
if [ "${RECLAIM:-}" = 1 ]; then
    gone="$(mktemp -d)"
    r2_manifest "$repo" | cut -f1 | LC_ALL=C sort > "$gone/now"
    cut -f1 "$baseline" | LC_ALL=C sort | LC_ALL=C comm -23 - "$gone/now" > "$gone/all"
    awk '/^refs\//' "$gone/all" > "$gone/refs"
    awk '/^(objects|deltas)\//' "$gone/all" > "$gone/objects"
    awk '!/^(refs|objects|deltas)\//' "$gone/all" > "$gone/other"
    # A repo that lost its summary or every ref is broken, not pruned:
    # deleting what it lacks would empty R2.
    if [ ! -f "$repo/summary.idx" ] || ! grep -q '^refs/heads/' "$gone/now"; then
        warn "the repo has no summary.idx or no refs: deleting nothing from $dest"
        deletes_ok=0
    else
        # Refs before the objects they name: a ref file R2 still serves must
        # never outlive its commit. If they could not all go, the objects wait
        # for the next run.
        delete_listed "stale ref file(s)" "$gone/refs"
        delete_listed "trimmed summaries and stale discovery file(s)" "$gone/other"
        if [ "$deletes_ok" = 1 ]; then
            delete_listed "orphaned object(s)" "$gone/objects"
        elif [ -s "$gone/objects" ]; then
            warn "objects not deleted: some refs are still in R2"
        fi
    fi
    rm -rf "$gone"
fi
if [ "$deletes_ok" = 1 ]; then
    state="$(date -u +%Y%m%dT%H%M%SZ)-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
    printf '%s\n' "$state" > "$repo/$R2_STATE_FILE"
    printf '%s\n' "$state" | rclone rcat "$dest/$R2_STATE_FILE"
    # The repo now matches R2 again: a second sync from it sends only what
    # changes after this point.
    r2_manifest "$repo" > "$baseline"
    log "R2 state -> $state"
else
    rm -f "$repo/$R2_STATE_FILE" "$baseline"
fi

log "R2 sync complete -> $dest"
