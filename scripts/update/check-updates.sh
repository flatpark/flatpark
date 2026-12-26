#!/usr/bin/env bash
# Run each app's update resolver, recompute its extra-data pins + metainfo
# release, and rewrite them in place. Prints the ids of apps that changed (one
# per line) — the update workflow turns those into a PR.
# Does NOT commit or open a PR itself.
#
# A resolver or pin rewrite that fails leaves the app on its current pin and
# only logs a warning, so a run where half the registry failed still looks
# clean. With FAILED_OUT set, each failure is also appended to that file as
# `<id>\t<reason>` (the reason is the last stderr line), which is what the
# update workflow turns into its resolver-failure alert.
#
# With RESOLVED_OUT set, each resolver that succeeds appends `<id>\t<its json>`
# there, so scripts/update/check-stale.mjs can tell a resolver that picked an old
# release (its filter stopped matching upstream's new naming) from one that is
# genuinely up to date.
#
# An app with `update.auto: false` is skipped too: its upstream opens the
# update PR itself and a pin-only refresh would race it. FORCE=1 runs its
# resolver anyway, for when that upstream PR doesn't come.
#
# Each resolver gets RESOLVER_TIMEOUT seconds (default 120), then it and every
# process it started are killed and it counts as a failed resolver. One curl
# without --max-time against a host that stops answering (Trae CN's API from a
# US runner) otherwise holds the whole sweep: update-check run 45810369271 sat
# on it for 40 minutes until cancelled.
#
# UPDATE_JOBS apps (default 8) resolve at once: a resolver mostly waits on an
# upstream API and, when its pin moved, on the download that hashes it, so
# one at a time made the sweep as long as all those waits added up. Each app's
# log, its FAILED_OUT/RESOLVED_OUT lines and the printed ids still come out
# in registry order.
#
# Usage: [FORCE=1] [RESOLVER_TIMEOUT=s] [UPDATE_JOBS=n] check-updates.sh [app-id ...]   (default: every app with an update cmd)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need node
need timeout
RESOLVER_TIMEOUT="${RESOLVER_TIMEOUT:-120}"
UPDATE_JOBS="${UPDATE_JOBS:-8}"

apps=()
while IFS= read -r id; do apps+=("$id"); done < <("$ROOT/scripts/registry/scan-registry.sh" --ids "$@")
[ "${#apps[@]}" -gt 0 ] || die "registry scan returned no apps"
preload_apps "${apps[@]}"

# Per app, in $work: <id>.log (everything it printed), <id>.failed,
# <id>.resolved and <id>.changed, merged in registry order once it is done.
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT

# record_failure <id> <reason>
record_failure() {
    printf '%s\t%s\n' "$1" "$(printf '%s' "$2" | tr '\t\n' '  ')" >> "$work/$1.failed"
}
# record_resolved <id> <resolver json>   (raw newlines in JSON are only whitespace)
record_resolved() {
    printf '%s\t%s\n' "$1" "$(printf '%s' "$2" | tr '\t\n' '  ')" >> "$work/$1.resolved"
}

# Last non-blank stderr line of the failed step, or its exit code when it
# printed nothing. `|| true`: grep finds no line in an empty $errf, and under
# pipefail that killed the whole sweep (update-check run 50933919453, a
# resolver whose `jq -e` failed without a word).
last_err() {
    local line
    line="$(grep -v '^[[:space:]]*$' "$errf" | tail -n1 || true)"
    printf '%s' "${line:-exit $1}"
}

# update_one <id>: resolve one app and rewrite its pins; runs in a subshell.
update_one() {
    local id="$1" errf="$work/$1.err" resolver_json rc reason metainfo version
    load_app "$id"
    [ -n "${APP_UPDATE_COMMAND:-}" ] || { log "$id: no update command, skipping"; return 0; }
    [ "$APP_UPDATE_AUTO" != false ] || [ "${FORCE:-}" = 1 ] ||
        { log "$id: update.auto is false (upstream sends the PR), skipping"; return 0; }
    [ -f "$MANIFEST" ] || { warn "$id: manifest not found ($MANIFEST)"; return 0; }

    log "$id: resolving via $APP_UPDATE_COMMAND"
    # GNU timeout puts the command in its own process group and signals the
    # group, so a hung curl under the resolver dies with it.
    set +e
    resolver_json="$( cd "$APP_SRC" && timeout -k 10 "$RESOLVER_TIMEOUT" bash -c "$APP_UPDATE_COMMAND" 2>"$errf" )"
    rc=$?
    set -e
    if [ "$rc" != 0 ]; then
        cat "$errf" >&2
        case "$rc" in
            124|137) reason="timed out after ${RESOLVER_TIMEOUT}s" ;;
            *)       reason="$(last_err "$rc")" ;;
        esac
        warn "$id: resolver failed ($reason)"
        record_failure "$id" "resolver failed: $reason"
        return 0
    fi
    cat "$errf" >&2
    record_resolved "$id" "$resolver_json"

    metainfo="$APP_SRC/$APP_ID.metainfo.xml"
    set +e
    version="$(printf '%s' "$resolver_json" | node "$ROOT/scripts/update/update-pins.mjs" "$MANIFEST" "$metainfo" 2>"$errf")"
    rc=$?
    set -e
    cat "$errf" >&2
    case "$rc" in
        0)  log "$id: pins updated -> ${version:-?}"; : > "$work/$id.changed" ;;
        10) log "$id: up to date" ;;
        *)  warn "$id: update-pins failed (exit $rc)"
            record_failure "$id" "update-pins failed: $(last_err "$rc")" ;;
    esac
}

# Merge finished apps, in registry order, as far as the first one still running.
printed=0
flush() {
    local id
    while [ "$printed" -lt "${#apps[@]}" ]; do
        id="${apps[$printed]}"
        [ -e "$work/$id.done" ] || return 0
        cat "$work/$id.log" >&2
        [ -z "${FAILED_OUT:-}" ] || [ ! -f "$work/$id.failed" ] || cat "$work/$id.failed" >> "$FAILED_OUT"
        [ -z "${RESOLVED_OUT:-}" ] || [ ! -f "$work/$id.resolved" ] || cat "$work/$id.resolved" >> "$RESOLVED_OUT"
        [ ! -e "$work/$id.changed" ] || printf '%s\n' "$id"
        printed=$((printed + 1))
    done
}

running=0
for id in "${apps[@]}"; do
    if [ "$running" -ge "$UPDATE_JOBS" ]; then
        wait -n || true
        running=$((running - 1))
        flush
    fi
    # A die inside (load_app on a broken descriptor) ends only this app's
    # subshell: it is recorded as a failure, and .done is written either way so
    # the merge does not wait on it forever.
    {
        ( update_one "$id" ) > "$work/$id.log" 2>&1 ||
            record_failure "$id" "$(grep -v '^[[:space:]]*$' "$work/$id.log" | tail -n1 || true)"
        : > "$work/$id.done"
    } &
    running=$((running + 1))
done
wait
flush
