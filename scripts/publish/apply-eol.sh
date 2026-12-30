#!/usr/bin/env bash
# Mark the refs of every app in config/end-of-life.yml end-of-life, so
# installed copies hear why the app left and, for a rename, move to the new id.
#
# Run by publish.yml after the builds are imported and before publish-repo.sh
# regenerates and signs the summary, so a rename's new app and the old app's
# end-of-life commit go live in the same summary.
#
# For each entry, every ref of the id that is still in the repo:
#
#   app/<id>/<arch>/<branch>, runtime/<id>/<arch>/<branch> (a shared extension)
#       re-committed with --end-of-life="<reason> (<link>)", and for an entry with
#       `rebase` --end-of-life-rebase=<id>=<rebase> when the repo has the new
#       id's ref on the same arch and branch. `flatpak update` then asks
#       "Replace?", installs the new id with this one as its previous id, and
#       uninstalls this one; the new app's first run renames ~/.var/app/<id>
#       to its own. Without that ref (an arch the new app doesn't build) the
#       ref gets the notice alone, since a rebase to a ref that doesn't
#       exist fails the user's update.
#   runtime/<id>.{Debug,Locale,Sources}/...
#       the notice alone, never a rebase: --end-of-life-rebase matches a
#       prefix, so it would point <id>.Locale at <rebase>.Locale, which the
#       new app may not have. The new app's own extensions come with it.
#
# A ref whose current commit already carries exactly these values is left as
# it is, so running this on every publish adds nothing. A changed reason or
# rebase makes a new commit. build-commit-from keeps the files, the commit
# metadata (extra-data sources included) and the timestamp; only the
# end-of-life keys change.
#
# Deleting the refs is not done here: the weekly cleanup does it once the
# entry's retention has passed (prune-and-reclaim.sh, eol_kept_ids).
#
# Usage: apply-eol.sh [repo]      (REPO_DIR by default)
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need flatpak; need ostree; need gpg; need node
export GNUPGHOME="$GNUPGHOME_DIR"
repo="${1:-$REPO_DIR}"
[ -d "$repo/objects" ] || die "not an ostree repo: $repo"
mkdir -p "$repo/refs/remotes"     # see prune-and-reclaim.sh: R2 drops empty dirs

EOL_LINK="${EOL_LINK:-${REPO_HOMEPAGE%/}/docs/reference/delisted/}"

entries="$(eol_entries)" || die "invalid $EOL_FILE"
[ -n "$entries" ] || { log "end-of-life: no entries"; exit 0; }

declare -A reason_of rebase_of
while IFS=$'\t' read -r id _date _retain rebase reason; do
    [ -n "$id" ] || continue
    # check-end-of-life.sh fails such a PR; never mark a listed app on a slip.
    if [ -f "$REGISTRY_DIR/$id/flatpark.yml" ]; then
        warn "end-of-life: $id is still in the registry; skipped"
        continue
    fi
    reason_of[$id]="$reason"
    [ "$rebase" = - ] || rebase_of[$id]="$rebase"
done <<<"$entries"

# The string value of a commit metadata key, or nothing when the commit has
# none. `ostree show --print-metadata-key` prints it as GVariant text: quoted
# with ' (or " when the string holds a '), with backslash escapes.
meta_string() {     # <ref> <key>
    local out
    out="$(ostree --repo="$repo" show --print-metadata-key="$2" "$1" 2>/dev/null)" || return 0
    node -e '
        let s = process.argv[1].trim();
        const q = s[0];
        if ((q === "\x27" || q === "\"") && s.endsWith(q)) s = s.slice(1, -1);
        s = s.replace(/\\(u[0-9a-fA-F]{4}|U[0-9a-fA-F]{8}|x[0-9a-fA-F]{2}|[0-7]{1,3}|.)/g, (m, e) => {
            if (/^[uUx]/.test(e)) return String.fromCodePoint(parseInt(e.slice(1), 16));
            if (/^[0-7]/.test(e)) return String.fromCharCode(parseInt(e, 8));
            return { n: "\n", t: "\t", r: "\r", a: "\x07", b: "\b", f: "\f", v: "\v" }[e] ?? e;
        });
        process.stdout.write(s);
    ' "$out"
}

signing_args sign
marked=0 kept=0
while IFS= read -r ref; do
    case "$ref" in *:*) continue ;; app/*|runtime/*) ;; *) continue ;; esac
    rest="${ref#*/}"; name="${rest%%/*}"; tail="${rest#*/}"   # tail: <arch>/<branch>
    kind="${ref%%/*}"
    target=""
    if [ -n "${reason_of[$name]+x}" ]; then
        id="$name"
        if [ -n "${rebase_of[$id]+x}" ]; then
            target="$kind/${rebase_of[$id]}/$tail"
            if ! ostree --repo="$repo" rev-parse "$target" >/dev/null 2>&1; then
                warn "end-of-life: $ref: no $target in the repo; notice without rebase"
                target=""
            fi
        fi
    else
        [ "$kind" = runtime ] || continue
        id="$(ref_registry_id "$ref")"           # <id> of <id>.Debug/.Locale/.Sources
        [ -n "$id" ] && [ -n "${reason_of[$id]+x}" ] || continue
    fi
    msg="${reason_of[$id]} ($EOL_LINK)"

    if [ "$(meta_string "$ref" ostree.endoflife)" = "$msg" ] &&
       [ "$(meta_string "$ref" ostree.endoflife-rebase)" = "$target" ]; then
        kept=$((kept + 1))
        continue
    fi
    args=(--end-of-life="$msg")
    if [ -n "$target" ]; then
        args+=(--end-of-life-rebase="$id=${rebase_of[$id]}")
    else
        # Clears a rebase an earlier run set (the entry lost it, or the new
        # app lost this arch): given any --end-of-life-rebase, build-commit-from
        # drops the old key, and writes a new one only for a matching prefix.
        args+=(--end-of-life-rebase="org.flatpark.NoRebase=org.flatpark.NoRebase")
    fi
    flatpak build-commit-from --no-update-summary --src-ref="$ref" "${args[@]}" \
        "${sign[@]}" "$repo" "$ref" >/dev/null
    log "end-of-life: $ref${target:+ -> $target}"
    marked=$((marked + 1))
done < <(ostree --repo="$repo" refs | sort)
log "end-of-life: $marked ref(s) marked, $kept already up to date"
