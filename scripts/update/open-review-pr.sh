#!/usr/bin/env bash
# Put one app's pin refresh on its own PR for a tester instead of merging it.
# Used by update-check.yml and update-app.yml for the apps needs-review.sh
# names. The PR lives on auto/review-<app-id>, carries the needs-testers label
# (so pr-test-repo.yml publishes its build to test.flatpark.org/pr/<N>/) and is
# never merged by CI; a person merges it after testing, and that push to main
# runs publish.yml like any other merge.
#
# Expects HEAD at main's tip with the app's recomputed files in the working
# tree under registry/<app-id>/, other apps' changes possibly beside them.
# Commits only that app's directory, and leaves the checkout detached at the
# same commit with that directory back as it was, so the caller can go on
# with the remaining apps.
#
# A later version refreshes the same PR (force-push, new title and text),
# except:
# - Someone pushed to the branch (a commit not by flatpark-bot while the PR is
#   open), typically to add a dependency the new version needs: their work is
#   kept and the new version is only mentioned in a comment, once.
# - A PR for this exact version was closed without merging: that version was
#   turned down, so it is not opened again. The next version opens a new PR.
#
# Prints the PR number on stdout (nothing when it skipped).
# Usage: open-review-pr.sh <app-id> <reason> [<where the update came from>]
set -euo pipefail
id="$1" reason="$2" origin="${3:-}"
dir="registry/$id"
branch="auto/review-$id"
bot_name="flatpark-bot" bot_email="bot@flatpark.org"
base="$(git rev-parse HEAD)"

restore() {
    git checkout -q --detach "$base"
    git checkout -q "$base" -- "$dir" 2>/dev/null || true
    git clean -fdq -- "$dir"
}
trap restore EXIT

newest_version() {
    grep -o -m1 '<release [^>]*version="[^"]*"' | sed 's/.*version="\([^"]*\)".*/\1/' || true
}
version="$(newest_version < "$dir/$id.metainfo.xml")"
version="${version:-latest}"
old="$(git show "$base:$dir/$id.metainfo.xml" 2>/dev/null | newest_version)"
title="Update $id to $version (needs testing)"

if gh pr list --head "$branch" --state closed --limit 50 --json title,mergedAt \
     -q '.[] | select(.mergedAt == null) | .title' | grep -Fxq -- "$title"; then
    echo "$id: a PR for $version was closed without merging; not reopening it" >&2
    exit 0
fi

pr="$(gh pr list --head "$branch" --state open --json number -q '.[0].number // empty')"
fetched=""
if [ -n "$pr" ] && git fetch -q --depth=1 origin "$branch" 2>/dev/null; then
    fetched="$(git rev-parse FETCH_HEAD)"
    author="$(git log -1 --format=%ae "$fetched")"
    if [ "$author" != "$bot_email" ]; then
        echo "$id: #$pr has commits by $author; leaving the branch alone" >&2
        if ! gh pr view "$pr" --json comments -q '.comments[].body' | grep -Fq -- "\`$version\`"; then
            gh pr comment "$pr" --body "$(printf 'Upstream now has `%s`. This branch has commits from someone other than the bot, so it is not refreshed automatically. Re-run the resolver here (`./scripts/update/check-updates.sh %s`) if the new version should go into this PR.' "$version" "$id")" >&2
        fi
        printf '%s\n' "$pr"
        exit 0
    fi
fi

# What the resolver wrote besides the two pin files. Not a reason to hold the
# PR back (nothing here merges by itself), but the reviewer should know.
stray="$(git status --porcelain --untracked-files=all -- "$dir" | sed 's/^...//' \
           | grep -vxF -e "$dir/$id.yml" -e "$dir/$id.metainfo.xml" || true)"

git checkout -q -B "$branch" "$base"
git add -A -- "$dir"
git -c user.name="$bot_name" -c user.email="$bot_email" \
    commit -q -m "chore(update): $id ${version} (needs testing)"
# Both sweeps a day recompute the same pins until someone acts on the PR.
# Pushing them again would only re-run pr-checks and rebuild the test repo.
if [ -n "$fetched" ] && git diff --quiet "$fetched" HEAD -- "$dir"; then
    echo "$id: #$pr already carries $version" >&2
    printf '%s\n' "$pr"
    exit 0
fi
git push -q -f origin "$branch"

body="$(printf '%s\n\n**Why this one waits for a tester:** %s\n\nVersion: `%s` → `%s`. The payload was unpacked with this app'"'"'s `apply_extra.sh` before the PR opened, but an unpack check does not show whether the app still runs, so CI does not merge it.\n\n- The `needs-testers` label publishes this PR'"'"'s build to a test repository; the bot comment below has the install command.\n- Merge after testing: the merge publishes the update.\n- Close to skip this version. It is not reopened; the next upstream version opens a new PR.\n- Newer upstream versions refresh this PR until someone pushes to the branch.' \
          "${origin:-Pin refresh from the update sweep.}" "$reason" "${old:-?}" "$version")"
if [ -n "$stray" ]; then
    body="$(printf '%s\n\n**The resolver also wrote these files**, which a pin refresh normally never touches:\n\n```\n%s\n```' "$body" "$stray")"
fi

if [ -z "$pr" ]; then
    gh pr create --base main --head "$branch" --title "$title" --body "$body" --label needs-testers >&2
    pr="$(gh pr list --head "$branch" --state open --json number -q '.[0].number // empty')"
else
    gh pr edit "$pr" --title "$title" --body "$body" >&2
fi
printf '%s\n' "$pr"
