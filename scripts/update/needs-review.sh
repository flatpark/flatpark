#!/usr/bin/env bash
# Say why one app's pending pin refresh should wait for a tester instead of
# being merged by CI. Prints the reason on stdout, or nothing when the update
# can merge on its own. Run after check-updates.sh rewrote the app, before
# anything is committed: the old version is read from HEAD, the new one from
# the working tree.
#
# Two things hold an update back:
# - `update.review: "<reason>"` in flatpark.yml: every update of the app waits.
#   For apps an update can break in ways an unpack check does not see, such as
#   Debian/RPM libraries filled in beside upstream's build, or encryption and
#   sync that touch the user's data.
# - A major version bump: the first number of the newest metainfo <release>
#   went up (1.9 -> 2.0, 0.9 -> 1.0, 2026.12 -> 2027.1). `update.major_review:
#   false` turns this off for an app whose first number moves on every
#   release (a browser's 143 -> 144, a bare build number).
#
# Usage: needs-review.sh <app-id>
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
[ "$#" = 1 ] || die "usage: needs-review.sh <app-id>"
load_app "$1"

if [ -n "$APP_UPDATE_REVIEW" ]; then
    printf '%s\n' "$APP_UPDATE_REVIEW"
    exit 0
fi
[ "$APP_UPDATE_MAJOR_REVIEW" != false ] || exit 0

# newest_version: the first <release version="…"> of a metainfo on stdin.
newest_version() {
    grep -o -m1 '<release [^>]*version="[^"]*"' | sed 's/.*version="\([^"]*\)".*/\1/' || true
}
# major <version>: its first run of digits (v2.3 -> 2), or nothing.
major() {
    [[ "$1" =~ ^[^0-9]*([0-9]+) ]] && printf '%s' "$((10#${BASH_REMATCH[1]}))"
}

metainfo="$APP_ID.metainfo.xml"
[ -f "$APP_SRC/$metainfo" ] || exit 0
new="$(newest_version < "$APP_SRC/$metainfo")"
old="$(git -C "$APP_SRC" show "HEAD:./$metainfo" 2>/dev/null | newest_version)"
old_major="$(major "$old")"
new_major="$(major "$new")"
if [ -n "$old_major" ] && [ -n "$new_major" ] && [ "$new_major" -gt "$old_major" ]; then
    printf 'major version bump: %s -> %s\n' "$old" "$new"
fi
