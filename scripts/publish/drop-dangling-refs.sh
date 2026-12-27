#!/usr/bin/env bash
# Drop refs whose commit object is not in the repo.
#
# Why this exists: a ref file can outlive its commit in R2 — left by a cleanup
# from before sync-r2.sh deleted what the repo dropped, or by a run whose ref
# delete failed while a later one reclaimed the objects. The R2 reconcile pulls
# it into the local repo, where the next summary regeneration (flatpak
# build-export does one on export) hard-fails with "No such metadata object
# <commit>.commit". That wedges every publish, not just one.
#
# Only local. In publish R2 keeps its copy (publish never deletes); cleanup's
# full pull brings it back, this sweep drops it again, and its sync (RECLAIM=1)
# deletes the ref file from R2 like anything else the run removed. That is safe
# for a listed app too: right after a pull the object store is R2's, so the
# commit is gone from R2 as well and the ref is a dead pointer the new summary
# drops anyway; the app's next build exports a fresh one.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need ostree
repo="${1:-$REPO_DIR}"
[ -d "$repo/objects" ] || die "not an ostree repo: $repo"
# Object stores do not preserve empty directories; R2 omits refs/remotes/ when
# it is empty and `ostree refs` fails without it.
mkdir -p "$repo/refs/remotes"

dropped=0
while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    case "$ref" in *:*) continue ;; esac      # remote ref, not ours to touch
    commit="$(ostree --repo="$repo" rev-parse "$ref" 2>/dev/null || true)"
    [ -n "$commit" ] \
        && [ -f "$repo/objects/${commit:0:2}/${commit:2}.commit" ] \
        && continue
    warn "dangling ref $ref -> ${commit:-<unreadable>}: commit object missing, dropping"
    ostree --repo="$repo" refs --delete "$ref"
    dropped=$((dropped + 1))
done < <(ostree --repo="$repo" refs)

log "dangling refs dropped: $dropped"
