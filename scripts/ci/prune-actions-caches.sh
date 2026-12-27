#!/usr/bin/env bash
# Delete the Actions caches nothing restores any more.
#
#   prune-actions-caches.sh            delete
#   DRY_RUN=1 prune-actions-caches.sh  list what would be deleted
#
# publish.yml saves the repo, screenshot and link-preview card caches under a
# fresh key every run, and both workflows restore them by prefix
# (restore-keys), which only ever picks the newest entry: every older one is
# dead weight. At one repo cache per publish they reached the ~10 GB quota
# within days, so the newest of each prefix is kept and the rest deleted, once
# a day (cleanup.yml). Between two sweeps GitHub's own eviction, least recently
# used first, takes the old entries before the newest, which every publish
# restores. A publish only saves its cache when it succeeds, so the newest is
# always a good one. The npm cache is keyed by the lockfile alone and never
# accumulates.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
need gh

for prefix in flatpak-repo- flatpark-screenshots- flatpark-og-; do
    gh cache list --key "$prefix" --sort created_at --order desc \
        --limit 1000 --json id,key -q '.[1:][] | "\(.id) \(.key)"' |
    while read -r id key; do
        if [ "${DRY_RUN:-}" = 1 ]; then
            log "would delete $key"
        else
            log "delete $key"
            gh cache delete "$id"
        fi
    done
done
