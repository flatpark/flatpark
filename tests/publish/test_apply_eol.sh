#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless ostree flatpak gpg node
use_tmp; trap "cat \"\$tmp/log\" 2>/dev/null; rm -rf \"\$tmp\"" EXIT

registry="$tmp/registry"
for id in org.new.App org.live.App org.listed.App; do
    mkdir -p "$registry/$id"; touch "$registry/$id/flatpark.yml"
done
env_common=(OUT_DIR="$tmp/out" GNUPGHOME_DIR="$tmp/gnupg" REGISTRY_DIR="$registry"
            EOL_FILE="$tmp/eol.yml" EOL_LINK="https://flatpark.example/delisted/")
env "${env_common[@]}" "$ROOT/scripts/build/gen-signing-key.sh" >/dev/null

repo="$tmp/repo"
ostree --repo="$repo" init --mode=archive-z2
commit() {   # <ref>
    local tree="$tmp/tree"
    rm -rf "$tree"; mkdir -p "$tree/files"; printf '%s\n' "$1" > "$tree/files/x"
    printf '[Application]\nname=x\n' > "$tree/metadata"
    ostree --repo="$repo" commit --branch="$1" --subject=t \
        --add-metadata-string=xa.extra-data-sources-test=kept "$tree" >/dev/null
}
for ref in app/org.old.App/x86_64/stable app/org.old.App/aarch64/stable runtime/org.old.App.Locale/x86_64/stable \
           app/org.new.App/x86_64/stable app/org.gone.App/x86_64/stable app/org.live.App/x86_64/stable \
           app/org.listed.App/x86_64/stable runtime/org.example.Platform/x86_64/50; do
    commit "$ref"
done

cat > "$tmp/eol.yml" <<'EOF'
end-of-life:
  - id: org.old.App
    date: 2026-12-28
    rebase: org.new.App
    reason: "Renamed to org.new.App; it's the same app, and \"Replace?\" moves your data."
  - id: org.gone.App
    date: 2026-12-30
    reason: 上游已停止开发, 请卸载: flatpak uninstall org.gone.App
  - id: org.listed.App
    date: 2026-12-30
    reason: A slip; the app is still listed.
EOF
apply() { env "${env_common[@]}" "$ROOT/scripts/publish/apply-eol.sh" "$repo" 2>>"$tmp/log"; }
meta() { ostree --repo="$repo" show --print-metadata-key="$2" "$1" 2>/dev/null || echo "<none>"; }
rev() { ostree --repo="$repo" rev-parse "$1"; }

declare -A before
while read -r ref; do before[$ref]="$(rev "$ref")"; done < <(ostree --repo="$repo" refs)
apply

# The renamed app: the notice, and a rebase where the new id has the arch.
# (GVariant text: the second run below, which compares the decoded strings,
# changing nothing shows the quotes and escapes round-trip.)
assert_contains <(meta app/org.old.App/x86_64/stable ostree.endoflife) 'Replace?\" moves your data. (https://flatpark.example/delisted/)'
assert_eq "$(meta app/org.old.App/x86_64/stable ostree.endoflife-rebase)" "'app/org.new.App/x86_64/stable'"
# org.new.App has no aarch64 build: a rebase there would fail the update.
assert_eq "$(meta app/org.old.App/aarch64/stable ostree.endoflife-rebase)" "<none>"
assert_contains "$tmp/log" "app/org.old.App/aarch64/stable: no app/org.new.App/aarch64/stable in the repo"
[ "$(meta app/org.old.App/aarch64/stable ostree.endoflife)" != "<none>" ] || { echo "FAIL: aarch64 lacks the notice"; exit 1; }
# Its Locale gets the notice, never a rebase to org.new.App.Locale.
[ "$(meta runtime/org.old.App.Locale/x86_64/stable ostree.endoflife)" != "<none>" ] || { echo "FAIL: Locale lacks the notice"; exit 1; }
assert_eq "$(meta runtime/org.old.App.Locale/x86_64/stable ostree.endoflife-rebase)" "<none>"
# The rest of the commit metadata is carried over, and the commit is signed.
assert_eq "$(meta app/org.old.App/x86_64/stable xa.extra-data-sources-test)" "'kept'"
grep -q 'key ID' <<<"$(ostree --repo="$repo" show app/org.old.App/x86_64/stable)" || { echo "FAIL: EOL commit unsigned"; exit 1; }

# A plain de-listing; non-ASCII survives.
assert_contains <(meta app/org.gone.App/x86_64/stable ostree.endoflife) "上游已停止开发"
assert_eq "$(meta app/org.gone.App/x86_64/stable ostree.endoflife-rebase)" "<none>"

# Untouched: listed apps (even one listed by mistake), the new id, runtimes.
for ref in app/org.new.App/x86_64/stable app/org.live.App/x86_64/stable app/org.listed.App/x86_64/stable \
           runtime/org.example.Platform/x86_64/50; do
    assert_eq "$(rev "$ref")" "${before[$ref]}"
done
assert_contains "$tmp/log" "org.listed.App is still in the registry; skipped"
assert_contains "$tmp/log" "4 ref(s) marked, 0 already up to date"

# Running again changes nothing.
declare -A marked
while read -r ref; do marked[$ref]="$(rev "$ref")"; done < <(ostree --repo="$repo" refs)
: > "$tmp/log"; apply
while read -r ref; do assert_eq "$(rev "$ref")" "${marked[$ref]}"; done < <(ostree --repo="$repo" refs)
assert_contains "$tmp/log" "0 ref(s) marked, 4 already up to date"

# The entry loses its rebase and changes its reason: new commits, and the old
# rebase is cleared rather than left pointing at org.new.App.
sed -i '/rebase: org.new.App/d; s/^    reason: "Renamed.*/    reason: Gone after all./' "$tmp/eol.yml"
: > "$tmp/log"; apply
assert_eq "$(meta app/org.old.App/x86_64/stable ostree.endoflife)" "'Gone after all. (https://flatpark.example/delisted/)'"
assert_eq "$(meta app/org.old.App/x86_64/stable ostree.endoflife-rebase)" "<none>"
assert_contains "$tmp/log" "3 ref(s) marked, 1 already up to date"

echo "test_apply_eol: PASS"
