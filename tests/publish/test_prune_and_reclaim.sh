#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless ostree
use_tmp

registry="$tmp/registry"
mkdir -p "$registry/keep.App"
touch "$registry/keep.App/flatpark.yml"      # only the path is consulted

repo="$tmp/repo"
ostree --repo="$repo" init --mode=archive-z2
commit_branch() {   # <branch> <payload>
    local tree="$tmp/tree"
    rm -rf "$tree"; mkdir -p "$tree/files"; printf '%s\n' "$2" > "$tree/files/x"
    ostree --repo="$repo" commit --branch="$1" --subject=t "$tree" >/dev/null
}
# An app commit the way Flatpak writes one: /metadata next to /files, listing
# the extensions the build actually exported.
commit_app() {      # <branch> <metadata-body>
    local tree="$tmp/tree"
    rm -rf "$tree"; mkdir -p "$tree/files"; printf 'x\n' > "$tree/files/x"
    printf '%s\n' "$2" > "$tree/metadata"
    ostree --repo="$repo" commit --branch="$1" --subject=t "$tree" >/dev/null
}
commit_branch app/keep.App/x86_64/stable keep
commit_branch runtime/keep.App.Debug/x86_64/stable keep-debug
commit_branch app/gone.App/x86_64/stable gone
commit_branch runtime/gone.App.Debug/x86_64/stable gone-debug
commit_branch runtime/org.example.Platform/x86_64/50 platform

# Still in the registry, still exports its .Debug: nothing to reclaim.
mkdir -p "$registry/full.App"; touch "$registry/full.App/flatpark.yml"
commit_app app/full.App/x86_64/stable "[Application]
name=full.App

[Extension full.App.Debug]
directory=lib/debug"
commit_branch runtime/full.App.Debug/x86_64/stable full-debug

# Still in the registry, but the manifest gained no-debuginfo, so the current
# commit no longer declares the extension the previous build published.
mkdir -p "$registry/strip.App"; touch "$registry/strip.App/flatpark.yml"
commit_app app/strip.App/x86_64/stable "[Application]
name=strip.App"
commit_branch runtime/strip.App.Debug/x86_64/stable strip-debug

# Discovery files: one per registry id, and the de-listed app's left over.
for id in keep.App full.App strip.App gone.App; do echo ref > "$repo/$id.flatpakref"; done

gone_commit="$(ostree --repo="$repo" rev-parse app/gone.App/x86_64/stable)"
env OUT_DIR="$tmp/out" REGISTRY_DIR="$registry" \
    "$ROOT/scripts/publish/prune-and-reclaim.sh" "$repo" >/dev/null

refs="$tmp/refs-now.txt"
ostree --repo="$repo" refs > "$refs"

# The de-listed app loses its app ref AND the .Debug extension exported with it.
assert_contains "$refs" "app/keep.App/x86_64/stable"
assert_contains "$refs" "runtime/keep.App.Debug/x86_64/stable"
grep -q "gone.App" "$refs" && { echo "FAIL: de-listed refs survived"; exit 1; }
# A runtime that is not an app extension is never touched, registry or not.
assert_contains "$refs" "runtime/org.example.Platform/x86_64/50"

# An extension the app still declares survives; one it no longer declares does
# not, and the app itself is untouched either way.
assert_contains "$refs" "app/full.App/x86_64/stable"
assert_contains "$refs" "runtime/full.App.Debug/x86_64/stable"
assert_contains "$refs" "app/strip.App/x86_64/stable"
grep -q "runtime/strip.App.Debug" "$refs" && { echo "FAIL: orphaned extension ref survived"; exit 1; }
# keep.App's commit carries no /metadata at all, so orphanhood is unprovable and
# the extension is left alone rather than deleted on absence of evidence.
assert_contains "$refs" "runtime/keep.App.Debug/x86_64/stable"

# The ref files are gone from disk (sync-r2.sh deletes from R2 what the repo
# no longer has), live ones untouched.
assert_ok test ! -e "$repo/refs/heads/app/gone.App/x86_64/stable"
assert_ok test ! -e "$repo/refs/heads/runtime/gone.App.Debug/x86_64/stable"
assert_ok test ! -e "$repo/refs/heads/runtime/strip.App.Debug/x86_64/stable"
assert_file "$repo/refs/heads/runtime/full.App.Debug/x86_64/stable"

# The de-listed app's .flatpakref goes with it; listed apps keep theirs.
assert_ok test ! -e "$repo/gone.App.flatpakref"
for id in keep.App full.App strip.App; do assert_file "$repo/$id.flatpakref"; done

# ...and the objects they pinned are pruned, without touching live ones.
assert_ok test ! -e "$repo/objects/${gone_commit:0:2}/${gone_commit:2}.commit"
keep="$(ostree --repo="$repo" rev-parse app/keep.App/x86_64/stable)"
assert_file "$repo/objects/${keep:0:2}/${keep:2}.commit"

# --- end-of-life retention ---------------------------------------------------
# Three apps left the registry with an end-of-life entry: one within retention
# keeps its refs (and its .Debug), one past it and one with `retain: none`
# lose them. All three lose their .flatpakref: nobody installs them new.
cat > "$tmp/eol.yml" <<'YML'
end-of-life:
  - id: org.eol.Kept
    date: 2026-12-20
    reason: Renamed.
  - id: org.eol.Expired
    date: 2026-01-01
    reason: Gone.
  - id: org.eol.Now
    date: 2026-12-29
    retain: none
    reason: Withdrawn.
YML
for id in org.eol.Kept org.eol.Expired org.eol.Now; do
    commit_branch "app/$id/x86_64/stable" "$id"
    commit_branch "runtime/$id.Debug/x86_64/stable" "$id-debug"
    echo ref > "$repo/$id.flatpakref"
done
env OUT_DIR="$tmp/out" REGISTRY_DIR="$registry" EOL_FILE="$tmp/eol.yml" EOL_NOW=2026-12-30 \
    "$ROOT/scripts/publish/prune-and-reclaim.sh" "$repo" >/dev/null 2>"$tmp/eol.log"
ostree --repo="$repo" refs > "$refs"
assert_contains "$refs" "app/org.eol.Kept/x86_64/stable"
assert_contains "$refs" "runtime/org.eol.Kept.Debug/x86_64/stable"
grep -qE "eol\.(Expired|Now)" "$refs" && { echo "FAIL: expired or retain: none refs survived"; exit 1; }
for id in org.eol.Kept org.eol.Expired org.eol.Now; do assert_ok test ! -e "$repo/$id.flatpakref"; done
assert_contains "$tmp/eol.log" "keeping refs of 1 id(s) within retention"

# An end-of-life file that doesn't parse stops the cleanup before it deletes.
commit_branch app/org.eol.Later/x86_64/stable later
printf 'end-of-life:\n  - id: broken\n' > "$tmp/bad.yml"
if env OUT_DIR="$tmp/out" REGISTRY_DIR="$registry" EOL_FILE="$tmp/bad.yml" \
       "$ROOT/scripts/publish/prune-and-reclaim.sh" "$repo" >/dev/null 2>&1; then
    echo "FAIL: cleanup ran with an invalid end-of-life file"; exit 1
fi
assert_contains <(ostree --repo="$repo" refs) "app/org.eol.Later/x86_64/stable"

echo "test_prune_and_reclaim: PASS"
