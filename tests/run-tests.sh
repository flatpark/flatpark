#!/usr/bin/env bash
# Run tests/<group>/test_*.sh, several at once; report each and exit non-zero
# on any failure. A failing test's output is printed under its line; a passing
# test's only with -v.
#
#   tests/run-tests.sh [-j N] [-v] [filter ...]
#
# A filter keeps the tests whose path (relative to tests/) contains it:
# `tests/run-tests.sh update` runs tests/update/, `... test_alert` one test.
# -j (or TEST_JOBS) sets how many run at once; the default is the CPU count.
# Every test makes its own scratch dir, so none of them shares state.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
jobs="${TEST_JOBS:-$(nproc 2>/dev/null || echo 4)}"
verbose=0
filters=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -j) jobs="$2"; shift 2 ;;
        -j*) jobs="${1#-j}"; shift ;;
        -v) verbose=1; shift ;;
        -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) filters+=("$1"); shift ;;
    esac
done

tests=()
for t in "$ROOT"/tests/*/test_*.sh; do
    rel="${t#"$ROOT"/tests/}"
    if [ "${#filters[@]}" -gt 0 ]; then
        hit=0
        for f in "${filters[@]}"; do [[ "$rel" == *"$f"* ]] && hit=1; done
        [ "$hit" = 1 ] || continue
    fi
    tests+=("$rel")
done
[ "${#tests[@]}" -gt 0 ] || { echo "no test matches: ${filters[*]}"; exit 1; }

out="$(mktemp -d)"; trap 'rm -rf "$out"' EXIT

# run_one <rel>: writes <key>.log and <key>.rc (exit code, then seconds).
run_one() {
    local key="${1//\//__}" start=$SECONDS rc
    bash "$ROOT/tests/$1" > "$out/$key.log" 2>&1; rc=$?
    printf '%s %s\n' "$rc" "$((SECONDS - start))" > "$out/$key.rc"
}

# report <rel>: one line per finished test, in the order they finish.
fail=0; n_ok=0; n_skip=0; n_fail=0
report() {
    local key="${1//\//__}" rc secs
    read -r rc secs < "$out/$key.rc"
    if [ "$rc" != 0 ]; then
        printf 'FAIL %-44s %3ss\n' "$1" "$secs"
        sed 's/^/     | /' "$out/$key.log"
        fail=1; n_fail=$((n_fail + 1))
    elif grep -q ': SKIP' "$out/$key.log"; then
        printf 'skip %-44s %s\n' "$1" "$(grep -m1 -o 'SKIP.*' "$out/$key.log")"
        n_skip=$((n_skip + 1))
    else
        printf 'ok   %-44s %3ss\n' "$1" "$secs"
        [ "$verbose" = 0 ] || sed 's/^/     | /' "$out/$key.log"
        n_ok=$((n_ok + 1))
    fi
}

start=$SECONDS
pending=("${tests[@]}")
running=()
reap() {
    local still=() t
    for t in "${running[@]}"; do
        if [ -e "$out/${t//\//__}.rc" ]; then report "$t"; else still+=("$t"); fi
    done
    running=(${still[@]+"${still[@]}"})
}
for t in "${pending[@]}"; do
    while [ "${#running[@]}" -ge "$jobs" ]; do wait -n 2>/dev/null; reap; done
    run_one "$t" &
    running+=("$t")
done
wait
reap

echo "$n_ok passed, $n_skip skipped, $n_fail failed in $((SECONDS - start))s ($jobs at a time)"
exit "$fail"
