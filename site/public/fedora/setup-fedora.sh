#!/bin/sh
# Add Fedora Flatpaks with FlatPark's complementary application allowlist.
set -eu
export LC_ALL=C

REMOTE=fedora
REMOTE_URL=oci+https://registry.fedoraproject.org
FILTER_URL=https://flatpark.org/fedora/fedora.filter
scope=--system
source_file=
replace_filter=no

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'HELP'
Usage: setup-fedora.sh [--system | --user] [--filter-file FILE] [--replace-filter]
  --system           System-wide installation (default; may require sudo).
  --user             Per-user installation, no sudo.
  --filter-file FILE Use a local allowlist instead of downloading it.
  --replace-filter   Explicitly replace an existing Fedora remote's filter.
                     This may affect updates for apps outside the allowlist.
HELP
}
while [ "$#" -gt 0 ]; do
    case "$1" in
        --system|--user) scope=$1 ;;
        --filter-file) [ "$#" -ge 2 ] || fail 'Missing filter filename.'; source_file=$2; shift ;;
        --replace-filter) replace_filter=yes ;;
        -h|--help) usage; exit 0 ;;
        *) fail "Unknown option: $1" ;;
    esac
    shift
done
command -v flatpak >/dev/null 2>&1 || fail 'Install Flatpak for your distribution first: https://flatpak.org/setup/'

if [ "$scope" = --system ]; then
    filter_dir=/etc/flatpak/filters
    other_scope=--user
    if [ "$(id -u)" -ne 0 ]; then
        command -v sudo >/dev/null 2>&1 || fail 'sudo is required for --system; use --user instead.'
    fi
else
    [ "$(id -u)" -ne 0 ] || fail 'Run --user as your normal user, not root.'
    filter_dir=${XDG_CONFIG_HOME:-$HOME/.config}/flatpak/filters
    other_scope=--system
fi
filter_path=$filter_dir/fedora.filter
case "$filter_path" in /*) ;; *) fail 'Filter path must be absolute.' ;; esac

priv() {
    if [ "$scope" = --system ] && [ "$(id -u)" -ne 0 ]; then
        sudo "$@"
    else
        "$@"
    fi
}

# Refuse to create an additional Fedora remote in the other default scope.
# Also protect existing remotes with custom URLs or filters in this scope.
other=$(flatpak remotes "$other_scope" --show-disabled --columns=name,url) || fail 'Cannot inspect other Flatpak scope.'
if printf '%s\n' "$other" | awk -v url="$REMOTE_URL" '$1=="fedora" || $2==url || $2==url"/" { found=1 } END { exit !found }'; then
    fail "A Fedora remote already exists in $other_scope; use that scope instead."
fi
remotes=$(flatpak remotes "$scope" --show-disabled --columns=name,url,filter,options) || fail 'Cannot inspect Flatpak remotes.'
if printf '%s\n' "$remotes" | awk -v url="$REMOTE_URL" '$1!="fedora" && ($2==url || $2==url"/") { found=1 } END { exit !found }'; then
    fail 'The Fedora registry is already configured under another remote name.'
fi
existing=$(printf '%s\n' "$remotes" | awk -F '\t' '$1=="fedora" {print; exit}')
if [ -n "$existing" ]; then
    existing_url=$(printf '%s\n' "$existing" | cut -f2)
    existing_filter=$(printf '%s\n' "$existing" | cut -f3)
    existing_options=$(printf '%s\n' "$existing" | cut -f4)
    case "$existing_url" in "$REMOTE_URL"|"$REMOTE_URL/") ;; *) fail 'Remote fedora has a different URL; refusing to modify it.' ;; esac
    case ",$existing_options," in *,disabled,*) fail 'The existing Fedora remote is disabled; enable it manually first.' ;; esac
    if [ "$existing_filter" != "$filter_path" ] && [ "$replace_filter" != yes ]; then
        fail 'Fedora already exists with a different or no filter. Review existing apps, then use --replace-filter if intended.'
    fi
fi

# Download/validate before changing local configuration.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM
if [ -n "$source_file" ]; then
    cat -- "$source_file" > "$work/filter"
else
    command -v curl >/dev/null 2>&1 || fail 'Install curl or use --filter-file.'
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --connect-timeout 15 --max-time 120 --output "$work/filter" "$FILTER_URL"
fi
# Strict format: deny everything, allow runtimes, then exact app IDs only.
# Accept future allowlist sizes without allowing wildcard app entries.
count=$(awk '
    /^[[:space:]]*($|#)/ { next }
    ++n == 1 { if ($0 != "deny *") bad=1; next }
    n == 2 { if ($0 != "allow runtime/*") bad=1; next }
    /^allow app\/[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$/ {
        if (seen[$2]++) bad=1
        apps++; next
    }
    { bad=1 }
    END { if (bad || !apps) exit 1; print apps }
' "$work/filter") || fail 'Invalid or empty application allowlist; no changes made.'

printf 'Configuring Fedora Flatpaks (%s allowed app IDs, %s).\n' "$count" "$scope"
if [ -n "$existing" ] && [ "$existing_filter" != "$filter_path" ]; then
    printf 'Warning: replacing the existing remote filter; apps outside the allowlist may be affected.\n' >&2
fi

# Atomic replacement: keep the previously installed filter intact on failure.
priv install -d -m 0755 "$filter_dir"
priv sh -c '
    set -eu
    tmp=$(mktemp "$2/.fedora.filter.XXXXXX")
    trap '\''rm -f "$tmp"'\'' EXIT
    install -m 0644 "$1" "$tmp"
    mv -f "$tmp" "$2/fedora.filter"
' sh "$work/filter" "$filter_dir"

if [ -n "$existing" ]; then
    priv flatpak remote-modify "$scope" --filter="$filter_path" "$REMOTE"
else
    priv flatpak remote-add "$scope" --filter="$filter_path" "$REMOTE" "$REMOTE_URL"
fi

# Refresh only this remote's app catalog, not installed applications.
if ! priv flatpak update "$scope" --appstream "$REMOTE"; then
    printf 'Remote configured, but refreshing AppStream failed. Retry: flatpak update %s --appstream fedora\n' "$scope" >&2
    exit 1
fi
printf '\nFedora Flatpaks configured. No applications were installed.\n'
printf 'List apps: flatpak remote-ls %s --app --columns=application fedora\n' "$scope"
printf 'Install:   flatpak install %s fedora APP_ID\n' "$scope"
