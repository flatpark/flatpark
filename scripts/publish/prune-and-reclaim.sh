#!/usr/bin/env bash
# Reclaim repo space (cleanup.yml):
#   1. delete refs for apps no longer in the registry (delist) — the app/<id>
#      ref and the runtime/<id>.{Debug,Locale,Sources} extensions exported with
#      it — and the .flatpakref of every id that left the registry. An id in
#      config/end-of-life.yml keeps its refs (apply-eol.sh marked them, so
#      installed copies see the notice) until EOL_RETAIN_DAYS past its date,
#      or not at all with `retain: none`; its .flatpakref goes at once, so
#      nobody installs it new,
#   1b. delete runtime/<id>.{Debug,Locale,Sources} refs whose app is still
#      listed but no longer declares that extension in its commit metadata —
#      otherwise step 2 pins the last build that did produce it, forever,
#   2. prune to the current commit of every remaining ref (keep current only —
#      fix forward, no rollback retention).
#
# Everything here is local. The caller re-signs the summary (publish-repo.sh)
# and runs sync-r2.sh with RECLAIM=1, which deletes from R2 exactly the files
# this removed — the difference between the repo and the pull baseline — after
# the new summary is live, refs before objects.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need ostree
repo="${1:-$REPO_DIR}"
[ -d "$repo/objects" ] || die "not an ostree repo: $repo"
# Object stores do not preserve empty directories. A bare OSTree repository
# normally has refs/remotes/, but R2 omits it when empty; `ostree refs` then
# fails before it can list the locally published refs.
mkdir -p "$repo/refs/remotes"
refs_n=0

# Ids whose refs stay for now (eol_kept_ids, lib/common.sh). An invalid
# end-of-life file stops the cleanup rather than deleting what it would keep.
kept_list="$(eol_kept_ids)" || die "cannot read $EOL_FILE"
declare -A eol_kept=()
while IFS= read -r id; do [ -z "$id" ] || eol_kept[$id]=1; done <<<"$kept_list"
log "end-of-life: keeping refs of ${#eol_kept[@]} id(s) within retention"

# 1. Delist: drop the refs of apps whose registry entry is gone
#    (ref_registry_id / ref_is_delisted live in lib/common.sh).
while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    case "$ref" in *:*) continue ;; esac      # remote ref, not ours to touch
    ref_is_delisted "$ref" || continue
    [ -z "${eol_kept[$(ref_registry_id "$ref")]+x}" ] || continue
    log "delist: removing ref $ref (no registry entry for $(ref_registry_id "$ref"))"
    ostree --repo="$repo" refs --delete "$ref"
    refs_n=$((refs_n + 1))
done < <(ostree --repo="$repo" refs)

# 1a. Delisted extensions: an extension from the registry has no app ref to hang
#     off, and only its metadata tells it apart from a runtime we have to keep.
#     Only an extension of an app (ExtensionOf ref=app/...), and not one a
#     listed app builds itself (`bundle: true`): that one ships with the app.
#     An extension whose parent left the registry has nothing to run in.
while IFS= read -r ref; do
    case "$ref" in
        *:*|runtime/*.Debug/*|runtime/*.Locale/*|runtime/*.Sources/*) continue ;;
        runtime/*) ;;
        *) continue ;;
    esac
    id="${ref#runtime/}"; id="${id%%/*}"
    [ ! -f "$REGISTRY_DIR/$id/flatpark.yml" ] || continue
    [ -z "${eol_kept[$id]+x}" ] || continue
    meta="$(ostree --repo="$repo" cat "$ref" /metadata 2>/dev/null)" || continue
    parent="$(awk -F'[=/]' '/^\[/ { s = ($0 == "[ExtensionOf]") } s && $1 == "ref" && $2 == "app" { print $3; exit }' <<<"$meta")"
    [ -n "$parent" ] || continue
    if [ -f "$REGISTRY_DIR/$parent/flatpark.yml" ]; then
        # A parent whose manifest can't be read keeps the ref: never delete on a guess.
        bundled="$(node "$ROOT/scripts/lib/read-extension-points.mjs" --bundled "$(manifest_of "$parent")")" || continue
        ! grep -qxF "$id" <<<"$bundled" || continue
    fi
    log "delist: removing extension ref $ref (no registry entry for $id)"
    ostree --repo="$repo" refs --delete "$ref"
    refs_n=$((refs_n + 1))
done < <(ostree --repo="$repo" refs)

# 1b. Orphaned extensions: drop a .Debug/.Locale/.Sources ref the app no longer
#     exports. Adding `no-debuginfo: true` (or `separate-locales: false`) stops
#     the next build from producing the extension, but the ref the *previous*
#     build published survives — and step 2 below then pins its commit forever,
#     so the objects are never reclaimed. com.tencent.wemeet.Debug sat there at
#     42.4 MB, the largest object set in the repo, on a commit from a build two
#     manifest revisions old.
#
#     Flatpak records what an app actually carries in the commit's /metadata, so
#     an `[Extension <id>.<Ext>]` section that is no longer there is proof the
#     ref is orphaned. Anything we cannot read that from is left alone: no
#     parent app ref (delist above owns that case), no /metadata, or an empty
#     one. Deleting on absence of evidence would take out live extensions.
while IFS= read -r ref; do
    [ -n "$ref" ] || continue
    case "$ref" in *:*) continue ;; esac      # remote ref, not ours to touch
    case "$ref" in
        runtime/*.Debug/*|runtime/*.Locale/*|runtime/*.Sources/*) ;;
        *) continue ;;
    esac
    ext_id="$(ref_registry_id "$ref")"
    [ -n "$ext_id" ] || continue
    rest="${ref#runtime/}"
    ext_name="${rest%%/*}"                    # <id>.<Ext>
    app_ref="app/$ext_id/${rest#*/}"          # app/<id>/<arch>/<branch>
    ostree --repo="$repo" rev-parse "$app_ref" >/dev/null 2>&1 || continue
    meta="$(ostree --repo="$repo" cat "$app_ref" /metadata 2>/dev/null)" || continue
    [ -n "$meta" ] || continue
    # A here-string, not printf | grep -q: bash's printf writes line by line, and
    # with pipefail grep closing the pipe on its match makes the pipeline fail
    # (SIGPIPE), which would read as "not exported" and delete a live ref.
    if grep -qF "[Extension $ext_name]" <<<"$meta"; then continue; fi
    log "orphan: removing ref $ref ($ext_id no longer exports [Extension $ext_name])"
    ostree --repo="$repo" refs --delete "$ref"
    refs_n=$((refs_n + 1))
done < <(ostree --repo="$repo" refs)

# gen-discovery.sh writes one <id>.flatpakref per registry id into the repo
# root, apps and shared extensions alike, and nothing else does: one whose id
# has no registry entry is a de-listed app's.
for f in "$repo"/*.flatpakref; do
    [ -f "$f" ] || continue
    id="$(basename "$f" .flatpakref)"
    [ ! -f "$REGISTRY_DIR/$id/flatpark.yml" ] || continue
    log "delist: removing $id.flatpakref (no registry entry)"
    rm -f "$f"
done

objects_before="$(find "$repo/objects" -type f | wc -l | tr -d ' ')"
# 2. Keep only the current commit of each ref.
log "pruning to current commit (depth=0, refs-only)"
ostree --repo="$repo" prune --refs-only --depth=0 >&2
objects_after="$(find "$repo/objects" -type f | wc -l | tr -d ' ')"
log "reclaim: $refs_n ref(s) deleted, $((objects_before - objects_after)) of $objects_before object file(s) pruned"
