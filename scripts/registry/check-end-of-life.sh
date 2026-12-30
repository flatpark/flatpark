#!/usr/bin/env bash
# Check config/end-of-life.yml against the registry (pr-checks):
#
#   - the file is valid (scripts/lib/read-eol.mjs);
#   - no entry names an id that is still in the registry: apply-eol.sh would
#     tell a listed app's users it is gone;
#   - an entry's `rebase` is in the registry, or is itself end-of-lifed (a
#     second rename): a rebase to an id nobody publishes fails the update;
#   - with <base> [head]: every registry/<id>/flatpark.yml the diff deletes
#     has an entry, so no app leaves without a notice to its users.
#
# Usage: check-end-of-life.sh [<base> [head]]
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need node

entries="$(eol_entries)" || die "invalid $EOL_FILE"
declare -A listed=()
while IFS=$'\t' read -r id _rest; do [ -z "$id" ] || listed[$id]=1; done <<<"$entries"

fail=0
err() { printf '::error file=%s::%s\n' "${EOL_FILE#"$ROOT"/}" "$1"; fail=1; }

while IFS=$'\t' read -r id _date _retain rebase _reason; do
    [ -n "$id" ] || continue
    [ ! -f "$REGISTRY_DIR/$id/flatpark.yml" ] ||
        err "$id is end-of-lifed but still in the registry: remove registry/$id/ or its entry"
    [ "$rebase" = - ] || [ -f "$REGISTRY_DIR/$rebase/flatpark.yml" ] || [ -n "${listed[$rebase]+x}" ] ||
        err "$id rebases to $rebase, which is not in the registry"
done <<<"$entries"

if [ -n "${1:-}" ]; then
    need git
    # --no-renames: a rename PR deletes registry/<old>/ and adds registry/<new>/,
    # which git would otherwise report as one renamed file.
    while IFS= read -r path; do
        id="${path%/flatpark.yml}"
        case "$id" in */*|'') continue ;; esac
        [ -n "${listed[$id]+x}" ] ||
            err "registry/$id/ is removed without an entry in ${EOL_FILE#"$ROOT"/}: add one (docs/project/policies.md#de-listing)"
    done < <(git -C "$REGISTRY_DIR" diff --no-renames --relative --name-only --diff-filter=D "$1" "${2:-HEAD}" -- .)
fi

[ "$fail" = 0 ] || exit 1
log "end-of-life: ${#listed[@]} entr$([ "${#listed[@]}" = 1 ] && echo y || echo ies) checked"
