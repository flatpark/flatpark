#!/usr/bin/env bash
# needs-review.sh decides which pin refreshes wait for a tester (update.review,
# a major version bump unless update.major_review is false), and
# open-review-pr.sh puts such an app on its own needs-testers PR: committing only
# that app, refreshing the PR on a new version, leaving a human's branch alone,
# not reopening a version that was turned down, and handing back a checkout
# where the other apps' changes are untouched.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node git jq
use_tmp

# --- a registry in a git checkout with an origin to push to
git init -q --bare "$tmp/origin.git"
git init -q -b main "$tmp/repo"
cd "$tmp/repo"
git config user.name tester; git config user.email tester@example.com
git remote add origin "$tmp/origin.git"
export REGISTRY_DIR="$tmp/repo/registry"

# mk_app <id> <version> [update lines]
mk_app() {
    local d="registry/$1"
    mkdir -p "$d"
    printf 'id: %s\nname: %s\nsummary: Fixture\nbuild:\n  manifest: %s.yml\n  branch: stable\n  mode: extra-data\nupdate:\n  command: ./resolve-update.sh\n%s' \
        "$1" "$1" "$1" "${3:-}" > "$d/flatpark.yml"
    printf 'id: %s\nmodules: []\n' "$1" > "$d/$1.yml"
    set_version "$1" "$2"
}
# set_version <id> <version>: what update-pins does, minus the download.
set_version() {
    printf '<component>\n  <releases>\n    <release version="%s" date="2026-01-01" />\n  </releases>\n</component>\n' \
        "$2" > "registry/$1/$1.metainfo.xml"
    printf 'id: %s\n# pin for %s\nmodules: []\n' "$1" "$2" > "registry/$1/$1.yml"
}
mk_app io.flatpark.Plain 1.4
mk_app io.flatpark.Marked 1.4 $'  review: "bundles Debian libraries"\n'
mk_app io.flatpark.Browser 143.0.1 $'  major_review: false\n'
mk_app io.flatpark.Zero 0.9
mk_app io.flatpark.Build 1200
git add -A; git commit -qm init; git push -q origin main

nr() { "$ROOT/scripts/update/needs-review.sh" "$1"; }

# --- needs-review.sh
set_version io.flatpark.Plain 1.5
assert_eq "$(nr io.flatpark.Plain)" ""
set_version io.flatpark.Plain 2.0
assert_eq "$(nr io.flatpark.Plain)" "major version bump: 1.4 -> 2.0"
set_version io.flatpark.Plain v3.0.0
assert_eq "$(nr io.flatpark.Plain)" "major version bump: 1.4 -> v3.0.0"
assert_eq "$(nr io.flatpark.Marked)" "bundles Debian libraries"
set_version io.flatpark.Browser 144.0.0
assert_eq "$(nr io.flatpark.Browser)" ""
set_version io.flatpark.Zero 0.10
assert_eq "$(nr io.flatpark.Zero)" ""
set_version io.flatpark.Zero 1.0
assert_eq "$(nr io.flatpark.Zero)" "major version bump: 0.9 -> 1.0"
set_version io.flatpark.Build 1201
assert_eq "$(nr io.flatpark.Build)" "major version bump: 1200 -> 1201"
git checkout -q -- registry

# --- open-review-pr.sh, against a gh stub that keeps PRs in $GH_FX/prs.json
export GH_FX="$tmp/gh"; mkdir -p "$GH_FX/bin"; echo '[]' > "$GH_FX/prs.json"
cat > "$GH_FX/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
db="$GH_FX/prs.json"; echo "$*" >> "$GH_FX/calls"
arg() { local k="$1"; shift; while [ $# -gt 0 ]; do [ "$1" = "$k" ] && { printf '%s' "$2"; return; }; shift; done; }
case "$1 $2" in
  "pr list")
    head="$(arg --head "$@")"; state="$(arg --state "$@")"; q="$(arg -q "$@")"
    jq --arg h "$head" --arg s "$state" '[.[] | select(.headRefName == $h and .state == $s)]' "$db" | jq -r "$q" ;;
  "pr create")
    n=$(( $(jq 'length' "$db") + 100 ))
    jq --argjson n "$n" --arg h "$(arg --head "$@")" --arg t "$(arg --title "$@")" --arg b "$(arg --body "$@")" --arg l "$(arg --label "$@")" \
       '. + [{number: $n, headRefName: $h, state: "open", title: $t, body: $b, labels: [$l], mergedAt: null, comments: []}]' "$db" > "$db.new"
    mv "$db.new" "$db" ;;
  "pr edit")
    jq --argjson n "$3" --arg t "$(arg --title "$@")" --arg b "$(arg --body "$@")" \
       'map(if .number == $n then .title = $t | .body = $b else . end)' "$db" > "$db.new"; mv "$db.new" "$db" ;;
  "pr comment")
    jq --argjson n "$3" --arg b "$(arg --body "$@")" \
       'map(if .number == $n then .comments += [{body: $b}] else . end)' "$db" > "$db.new"; mv "$db.new" "$db" ;;
  "pr view")
    jq -r --argjson n "$3" '.[] | select(.number == $n)' "$db" | jq -r "$(arg -q "$@")" ;;
  *) echo "gh stub: unsupported: $*" >&2; exit 2 ;;
esac
EOF
chmod +x "$GH_FX/bin/gh"
export PATH="$GH_FX/bin:$PATH"
orp() { "$ROOT/scripts/update/open-review-pr.sh" "$@"; }
pr_field() { jq -r ".[] | select(.number == $1) | $2" "$GH_FX/prs.json"; }

base="$(git rev-parse HEAD)"
set_version io.flatpark.Marked 1.5
set_version io.flatpark.Plain 1.5        # another app in the same sweep
pr="$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)"
assert_eq "$pr" "100"
assert_eq "$(pr_field 100 .title)" "Update io.flatpark.Marked to 1.5 (needs testing)"
assert_eq "$(pr_field 100 '.labels[0]')" "needs-testers"
pr_field 100 .body | grep -qF '`1.4` → `1.5`' || { echo "FAIL: version line missing"; pr_field 100 .body; exit 1; }
# Back at the base, Marked restored, Plain's change still there for the batch.
assert_eq "$(git rev-parse HEAD)" "$base"
assert_eq "$(git status --porcelain)" " M registry/io.flatpark.Plain/io.flatpark.Plain.metainfo.xml
 M registry/io.flatpark.Plain/io.flatpark.Plain.yml"
# The branch carries Marked's refresh and nothing else.
assert_eq "$(git --git-dir="$tmp/origin.git" diff --name-only main auto/review-io.flatpark.Marked | sort | tr '\n' ' ')" \
    "registry/io.flatpark.Marked/io.flatpark.Marked.metainfo.xml registry/io.flatpark.Marked/io.flatpark.Marked.yml "
git checkout -q -- registry

# Same version again: nothing pushed.
before="$(git --git-dir="$tmp/origin.git" rev-parse auto/review-io.flatpark.Marked)"
set_version io.flatpark.Marked 1.5
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" "100"
assert_eq "$(git --git-dir="$tmp/origin.git" rev-parse auto/review-io.flatpark.Marked)" "$before"

# A newer version refreshes the same PR.
set_version io.flatpark.Marked 1.6
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" "100"
assert_eq "$(pr_field 100 .title)" "Update io.flatpark.Marked to 1.6 (needs testing)"
[ "$(git --git-dir="$tmp/origin.git" rev-parse auto/review-io.flatpark.Marked)" != "$before" ] \
    || { echo "FAIL: 1.6 was not pushed"; exit 1; }

# Someone pushes a fix to the branch: 1.7 only gets a comment, once.
git fetch -q origin auto/review-io.flatpark.Marked
git checkout -q -b human FETCH_HEAD
echo '# extra dependency' >> registry/io.flatpark.Marked/io.flatpark.Marked.yml
git commit -qam "add the dependency 1.6 needs"
git push -q origin human:auto/review-io.flatpark.Marked
human="$(git rev-parse HEAD)"
git checkout -q --detach "$base"
set_version io.flatpark.Marked 1.7
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" "100"
set_version io.flatpark.Marked 1.7   # the next sweep sees the same version
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" "100"
assert_eq "$(git --git-dir="$tmp/origin.git" rev-parse auto/review-io.flatpark.Marked)" "$human"
assert_eq "$(pr_field 100 '.comments | length')" "1"
pr_field 100 '.comments[0].body' | grep -qF '`1.7`' || { echo "FAIL: comment does not name 1.7"; exit 1; }
assert_eq "$(pr_field 100 .title)" "Update io.flatpark.Marked to 1.6 (needs testing)"

# Closed without merging: that version is not reopened, the next one is.
jq 'map(.state = "closed")' "$GH_FX/prs.json" > "$GH_FX/p" && mv "$GH_FX/p" "$GH_FX/prs.json"
jq 'map(.title = "Update io.flatpark.Marked to 1.7 (needs testing)")' "$GH_FX/prs.json" > "$GH_FX/p" && mv "$GH_FX/p" "$GH_FX/prs.json"
set_version io.flatpark.Marked 1.7
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" ""
assert_eq "$(git status --porcelain)" ""
set_version io.flatpark.Marked 1.8
assert_eq "$(orp io.flatpark.Marked "bundles Debian libraries" 2>/dev/null)" "101"
assert_eq "$(git --git-dir="$tmp/origin.git" show auto/review-io.flatpark.Marked:registry/io.flatpark.Marked/io.flatpark.Marked.yml | grep -c 'pin for 1.8')" "1"

echo "$TEST_NAME: ok"
