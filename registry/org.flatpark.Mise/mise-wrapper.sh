#!/bin/bash
# bin/mise of org.flatpark.Mise, the command apps put first in their PATH
# (docs/packagers/toolchains.md). mise's shims are symlinks to the mise it
# was run as, so every tool call made through a shim also comes through
# here: what this sets reaches the tool and its children, and the app's own
# environment is left alone. Changes ship with the extension, without
# rebuilding the apps that use it.

name="${0##*/}"

# Run the command $name from PATH past mise's own directories (the
# runtime's, the package's own), or fail as a missing command would.
past_mise() {
    local d dirs
    IFS=: read -ra dirs <<< "$PATH"
    for d in "${dirs[@]}"; do
        case "$d" in /app/lib/flatpark-mise/*|*/mise/shims|*/mise/shims/) continue ;; esac
        if [ -x "$d/$name" ] && [ ! -d "$d/$name" ]; then exec -a "$name" "$d/$name" "$@"; fi
    done
    echo "$name: command not found" >&2
    exit 127
}

# The switch: FLATPARK_MISE=off (flatpak override --user
# --env=FLATPARK_MISE=off <app-id>, back with =on) makes the app run as if
# mise weren't there: a tool's shim hands over to past_mise, and mise itself
# says it is off.
case "${FLATPARK_MISE:-on}" in
    off|0|false|no)
        [ "$name" != mise ] && past_mise "$@"
        echo "mise is switched off for this app (FLATPARK_MISE=${FLATPARK_MISE}); switch it on with: flatpak override --user --env=FLATPARK_MISE=on <app-id>" >&2
        exit 127 ;;
esac

# Left over from a mise on the host: flatpak run passes most of the caller's
# environment into the sandbox. Shell-hook state and directories that would
# point mise at the host's installs and configs; mise defaults to the app's
# own XDG directories (~/.var/app/<app-id>/), which is where it belongs here.
for v in $(compgen -e); do
    case "$v" in
        __MISE_*|MISE_SHELL|MISE_DATA_DIR|MISE_CONFIG_DIR|MISE_CACHE_DIR|MISE_STATE_DIR|\
        MISE_GLOBAL_CONFIG_FILE|MISE_SYSTEM_DATA_DIR|MISE_INSTALL_PATH|\
        GOROOT|GOBIN)
            unset "$v" ;;
    esac
done

# The app's data folder as the apps' PATH names it (/var/data is
# ~/.var/app/<app-id>/data), so that mise sees its shims on PATH.
export MISE_DATA_DIR=/var/data/mise

# Defaults only: an extension has no finish-args, and a value the user sets
# with flatpak override --env stays as it is.
# The binary is read-only and updates with the extension.
: "${MISE_SELF_UPDATE_AUTO:=false}"
# Backends that run plugin scripts instead of installing a release.
: "${MISE_DISABLE_BACKENDS:=asdf,vfox}"
export MISE_SELF_UPDATE_AUTO MISE_DISABLE_BACKENDS

# The tools a package suggests (/app/share/flatpark/mise/config.toml) are
# copied once into the app's own mise config, the first time mise runs. From
# then on they are the user's like any other: mise use / unuse / install.
# The marker keeps a tool the user removed from coming back.
seed=/app/share/flatpark/mise/config.toml
if [ -f "$seed" ] && [ ! -e "$MISE_DATA_DIR/.flatpark-seeded" ]; then
    conf="${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d"
    mkdir -p "$conf" "$MISE_DATA_DIR" \
        && { [ -e "$conf/flatpark.toml" ] || cp "$seed" "$conf/flatpark.toml"; } \
        && : > "$MISE_DATA_DIR/.flatpark-seeded"
fi

# mise starting itself again (hooks, tasks, mise x) goes through here too.
export __MISE_BIN=/app/lib/flatpark-mise/bin/mise

# exec -a keeps argv[0]: called as a shim (node, uv, ...), mise runs that tool.
# The binary must not be named mise, mise.* or mise-*: since 2026.12.10
# (jdx/mise#16928) mise on Linux reads the file the kernel ran (AT_EXECFN),
# and when that has a mise name it runs as mise and ignores an argv[0] that
# isn't a path to that same file. The shims link to this script, not to the
# binary, so every shim call would print mise's own output instead.
exec -a "$0" /app/lib/flatpark-mise/extra/bin/origin-mise-bin "$@"
