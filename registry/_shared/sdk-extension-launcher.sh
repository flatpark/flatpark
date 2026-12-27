#!/bin/bash

enable_sdk_extensions() {
    local sdk_dir=$1 extension dir
    local -a extensions=()

    # Flatpak only mounts extensions matching the runtime's extension point.
    # The mounted directory names are shared across Freedesktop, GNOME and KDE.
    if [[ ${FLATPAK_ENABLE_SDK_EXT:-} == '*' ]]; then
        for dir in "$sdk_dir"/*; do
            [[ -d $dir ]] && extensions+=("${dir##*/}")
        done
    else
        IFS=, read -r -a extensions <<< "${FLATPAK_ENABLE_SDK_EXT:-}"
    fi

    for extension in "${extensions[@]}"; do
        [[ -n $extension ]] || continue
        dir=$sdk_dir/$extension
        case "$extension" in
            .|..|*/*)
                printf 'flatpark-sdk: Invalid SDK extension "%s"\n' "$extension" >&2
                continue
                ;;
        esac
        if [[ ! -d $dir ]]; then
            printf 'flatpark-sdk: Requested SDK extension "%s" is not installed\n' "$extension" >&2
            continue
        fi

        if [[ -f $dir/enable.sh ]]; then
            if ! . "$dir/enable.sh"; then
                printf 'flatpark-sdk: Could not enable SDK extension "%s"\n' "$extension" >&2
            fi
        elif [[ -d $dir/bin ]]; then
            export PATH="${PATH:+$PATH:}$dir/bin"
        fi
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    enable_sdk_extensions /usr/lib/sdk
    exec "$@"
fi
