#!/bin/sh
set -eu

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
if [ -f "$script_dir/../registry/com.immurok.Settings/flatpark-owner.sh" ]; then
    repo_root=$(CDPATH= cd -- "$script_dir/.." && pwd)
else
    repo_root=$(CDPATH= cd -- "$script_dir/../.." && pwd)
fi
. "$repo_root/registry/com.immurok.Settings/flatpark-owner.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

state="$tmp/state"
mkdir -p "$state"
FLATPARK_OWNER_UID=1000 flatpark_ensure_owner "$state"
test "$(cat "$state/owner")" = 1000

printf '4242\n' > "$state/owner"
FLATPARK_OWNER_UID=1000 flatpark_ensure_owner "$state"
test "$(cat "$state/owner")" = 4242

echo 'owner bootstrap tests passed'
