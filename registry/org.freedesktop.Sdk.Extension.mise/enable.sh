#!/bin/sh
# Sourced by the IDE's SDK extension launcher before it starts child processes.
# Flatpak sets these XDG roots to writable, app-specific directories.
export MISE_DATA_DIR="${XDG_DATA_HOME:?}/mise"
export MISE_CONFIG_DIR="${XDG_CONFIG_HOME:?}/mise"
export MISE_CACHE_DIR="${XDG_CACHE_HOME:?}/mise"
export MISE_STATE_DIR="${XDG_STATE_HOME:-$HOME/.var/app/${FLATPAK_ID:?}/.local/state}/mise"

# Shims dispatch from the child's working directory without a shell hook.
export PATH="/usr/lib/sdk/mise/bin:$MISE_DATA_DIR/shims${PATH:+:$PATH}"
