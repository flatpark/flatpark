#!/bin/sh

flatpark_ensure_owner() {
    state_dir=$1
    owner_file="$state_dir/owner"
    [ -e "$owner_file" ] && return 0
    uid=${FLATPARK_OWNER_UID:-$(id -u)}
    case "$uid" in
        ''|*[!0-9]*) return 1 ;;
    esac
    umask 077
    printf '%s\n' "$uid" > "$owner_file"
}
