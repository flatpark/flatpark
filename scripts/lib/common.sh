#!/usr/bin/env bash
# Shared helpers for FlatPark publish tooling.
set -euo pipefail
log()  { printf '[flatpark] %s\n' "$*" >&2; }
warn() { printf '[flatpark] WARN: %s\n' "$*" >&2; }
die()  { printf '[flatpark] ERROR: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing command: $1"; }

# Two ways to run flatpak-builder, in this order:
#
#   1. A host `flatpak-builder` binary, when the machine has one. CI installs
#      it, because the sandboxed builder drives the build through the *host's*
#      flatpak over the session bus (a sandbox cannot nest another one) and a
#      headless runner has no bus it can reach — flatpak-spawn then fails,
#      the builder falls back to its bundled flatpak, and the first dependency
#      install dies with "Cannot autolaunch D-Bus without X11 $DISPLAY".
#   2. Otherwise the Flathub build of it, which is what a developer machine
#      uses: it carries the whole freedesktop SDK toolchain (bsdunzip,
#      appstreamcli, node, rpm2cpio, ...), so a manifest depends on that fixed
#      set instead of on whatever the distro happens to have installed.
#
# BUILDER_APP names the Flathub app; FLATPARK_FORCE_BUILDER_APP=1 skips the
# host binary even when one is installed (how you check locally what CI's
# counterpart would do, and the reverse of what CI does).
BUILDER_APP="${BUILDER_APP:-org.flatpak.Builder}"
have_host_flatpak_builder() {
    [ "${FLATPARK_FORCE_BUILDER_APP:-0}" = "1" ] && return 1
    command -v flatpak-builder >/dev/null 2>&1
}
have_builder_app() { flatpak info "$BUILDER_APP" >/dev/null 2>&1; }
need_flatpak_builder() {
    have_host_flatpak_builder && return 0
    need flatpak
    have_builder_app || die "no flatpak-builder: install the host package, or \
the Flathub app with 'flatpak install flathub $BUILDER_APP'"
}
# flatpak_builder [--cwd=DIR] [--env=VAR=VALUE]... -- [flatpak-builder arg...]
#
# The options are named after `flatpak run`'s because that is where they end up
# on the sandboxed path; the host path applies them itself.
flatpak_builder() {
    local cwd="" envs=() run_args=()
    while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do
        case "$1" in
            --cwd=*) cwd="${1#--cwd=}" ;;
            --env=*) envs+=("${1#--env=}") ;;
            *)       run_args+=("$1") ;;
        esac
        shift
    done
    [ "${1-}" = "--" ] && shift
    if have_host_flatpak_builder; then
        ( [ -n "$cwd" ] && cd "$cwd"
          exec env ${envs[@]+"${envs[@]}"} flatpak-builder "$@" )
        return
    fi
    [ -n "$cwd" ] && run_args+=("--cwd=$cwd")
    local e
    for e in ${envs[@]+"${envs[@]}"}; do run_args+=("--env=$e"); done
    flatpak run "${run_args[@]}" --command=sh "$BUILDER_APP" -c "$_FLATPAK_BUILDER_SH" flatpak-builder "$@"
}
# Runs the app's own launcher (which is what wires up the host flatpak), then
# shuts down the gpg-agent that ostree starts to sign the commit: it daemonizes
# inside the sandbox, and `flatpak run` does not return while anything in there
# is still alive — the build would finish and then hang forever. Only ever the
# agent for the keyring the caller pointed GNUPGHOME at, never the user's own.
_FLATPAK_BUILDER_SH='
flatpak-builder-wrapper "$@"; rc=$?
[ -n "${GNUPGHOME:-}" ] && gpgconf --kill all >/dev/null 2>&1
exit $rc
'
# Only the sandboxed builder is affected: it gets --filesystem=host, which
# covers /home and other real mounts but not the directories the sandbox
# substitutes with its own. A path under one of those exists on the host and is
# simply absent inside, so say so here rather than let the builder fail with a
# confusing "file not found" halfway in.
assert_builder_visible() {
    have_host_flatpak_builder && return 0
    local p real
    for p in "$@"; do
        [ -n "$p" ] || continue
        real="$(realpath -m "$p")"
        case "$real" in
            /tmp|/tmp/*|/var/tmp|/var/tmp/*|/run/*|/root|/root/*)
                die "$BUILDER_APP cannot see $p: the sandbox replaces /tmp, /var/tmp, /run and /root with its own. Use a path under \$HOME or the repo (out/) instead." ;;
        esac
    done
}
load_config() {
    ROOT="$1"
    local conf="${FLATPARK_CONF:-$ROOT/config/flatpark.conf}"
    if [ "${_FLATPARK_CONFIG_LOADED:-0}" = "1" ]; then
        [ "${REPO_FILE_URL-}" = "${_FLATPARK_REPO_FILE_URL_DEFAULT-}" ] && unset REPO_FILE_URL
        [ "${REPO_DIR-}" = "${_FLATPARK_REPO_DIR_DEFAULT-}" ] && unset REPO_DIR
        [ "${PAGES_DIR-}" = "${_FLATPARK_PAGES_DIR_DEFAULT-}" ] && unset PAGES_DIR
        [ "${PUBKEY_FILE-}" = "${_FLATPARK_PUBKEY_FILE_DEFAULT-}" ] && unset PUBKEY_FILE
    fi
    [ -f "$conf" ] || die "missing config: $conf"
    # shellcheck disable=SC1090
    . "$conf"
    _FLATPARK_CONFIG_LOADED=1
    _FLATPARK_REPO_FILE_URL_DEFAULT="${REPO_URL%/}/flatpark.flatpakrepo"
    _FLATPARK_REPO_DIR_DEFAULT="$OUT_DIR/repo"
    _FLATPARK_PAGES_DIR_DEFAULT="$OUT_DIR/site"
    _FLATPARK_PUBKEY_FILE_DEFAULT="$OUT_DIR/flatpark.pub.asc"
    local var
    for var in ROOT REPO_TITLE REPO_HOMEPAGE REPO_ICON REPO_COMMENT REPO_URL REPO_FILE_URL \
        RUNTIME_REPO_URL REMOTE_NAME RUNTIME_REMOTE_NAME VERIFY_REMOTE_NAME \
        REGISTRY_DIR EOL_FILE EOL_RETAIN_DAYS PACKAGING_REPO_URL PACKAGING_BRANCH \
        GNUPGHOME_DIR KEY_NAME KEY_EMAIL OUT_DIR REPO_DIR PAGES_DIR PUBKEY_FILE \
        ; do
        declare -g "$var=${!var}"
    done
    declare -g "_FLATPARK_CONFIG_LOADED=$_FLATPARK_CONFIG_LOADED"
    declare -g "_FLATPARK_REPO_FILE_URL_DEFAULT=$_FLATPARK_REPO_FILE_URL_DEFAULT"
    declare -g "_FLATPARK_REPO_DIR_DEFAULT=$_FLATPARK_REPO_DIR_DEFAULT"
    declare -g "_FLATPARK_PAGES_DIR_DEFAULT=$_FLATPARK_PAGES_DIR_DEFAULT"
    declare -g "_FLATPARK_PUBKEY_FILE_DEFAULT=$_FLATPARK_PUBKEY_FILE_DEFAULT"
}

# The registry id an OSTree ref belongs to, or nothing for refs that are not
# per-app: appstream*, ostree-metadata, and runtimes we did not export from an
# app. Used to decide whether a ref is still backed by registry/<id>/.
ref_registry_id() {
    local ref="$1" id
    case "$ref" in
        app/*)
            id="${ref#app/}"; id="${id%%/*}"
            ;;
        runtime/*)
            id="${ref#runtime/}"; id="${id%%/*}"
            case "$id" in
                *.Debug)   id="${id%.Debug}" ;;
                *.Locale)  id="${id%.Locale}" ;;
                *.Sources) id="${id%.Sources}" ;;
                *) return 0 ;;
            esac
            ;;
        *) return 0 ;;
    esac
    printf '%s\n' "$id"
}

# True when the ref belongs to an app that is no longer in the registry.
ref_is_delisted() {
    local id
    id="$(ref_registry_id "$1")"
    [ -n "$id" ] && [ ! -f "$REGISTRY_DIR/$id/flatpark.yml" ]
}

# config/end-of-life.yml (EOL_FILE) as tab-separated lines:
#   <id> <date> <retain|-> <rebase|-> <reason>
# (scripts/lib/read-eol.mjs). Fails on an invalid file: a publish or cleanup
# must not guess which refs to keep.
eol_entries() {
    node "$ROOT/scripts/lib/read-eol.mjs" "$EOL_FILE"
}

# The end-of-lifed ids whose refs the cleanup still keeps: listed without
# `retain: none`, and less than EOL_RETAIN_DAYS past their date. EOL_NOW (a
# date) stands in for today in tests.
eol_kept_ids() {
    local entries now id date retain _rest
    entries="$(eol_entries)" || return 1
    now="$(date -u -d "${EOL_NOW:-now}" +%s)"
    while IFS=$'\t' read -r id date retain _rest; do
        [ -n "$id" ] && [ "$retain" != none ] || continue
        [ "$(date -u -d "$date +$EOL_RETAIN_DAYS days" +%s)" -gt "$now" ] || continue
        printf '%s\n' "$id"
    done <<<"$entries"
}

app_record_path() {
    local app_id="$1"
    printf '%s/%s/flatpark.yml\n' "$REGISTRY_DIR" "$app_id"
}

# The R2 state token (pull-r2.sh, sync-r2.sh): a random value sync-r2.sh
# writes to $repo/.r2-state and to R2 as its very last step, after setting R2's
# copy to "dirty" before its first upload. A local repo whose token matches
# R2's is exactly what the last complete sync left there, so pull-r2.sh can
# trust it without listing the bucket.
R2_STATE_FILE=.r2-state

# r2_manifest <repo>: one "path<TAB>signature" line per file, sorted, for
# telling which files changed since a pull (sync-r2.sh uploads only those)
# and, in cleanup, which are gone (deleted from R2 with RECLAIM=1).
# Content-addressed files (objects/ except *.commitmeta, deltas/) never change
# under the same name, so their size is enough; everything else (refs,
# summaries, commitmeta, config, discovery files) is hashed. stats/ is not part
# of the repo (site-stats.yml owns it) and the token is not content.
r2_manifest() {
    local repo="$1"
    (
        cd "$repo" || exit 1
        find . -type f ! -path ./stats/\* ! -name "$R2_STATE_FILE" \
            \( \( -path ./objects/\* ! -name \*.commitmeta \) -o -path ./deltas/\* \) \
            -printf '%P\tsize:%s\n'
        find . -type f ! -path ./stats/\* ! -name "$R2_STATE_FILE" \
            ! \( \( -path ./objects/\* ! -name \*.commitmeta \) -o -path ./deltas/\* \) \
            -printf '%P\0' | xargs -0 -r md5sum | awk '{ p = substr($0, 35); print p "\tmd5:" $1 }'
    ) | LC_ALL=C sort
}

# Read the descriptors of many apps in one node process, for a loop that calls
# load_app on each: starting node per app was most of such a loop's time.
# load_app still reads one that is not cached (or that failed) on its own.
declare -gA _FP_DESC_CACHE=()
preload_apps() {
    [ "$#" -gt 0 ] || return 0
    need node
    local records=() id
    for id in "$@"; do records+=("$(app_record_path "$id")"); done
    eval "$(node "$ROOT/scripts/read-descriptor.mjs" --cache "${records[@]}")"
}

load_app() {
    local app_id="${1:?load_app: app id required}"
    local record app_dir
    record="$(app_record_path "$app_id")"
    [ -f "$record" ] || die "missing app registry entry: $record"
    app_dir="$(dirname "$record")"

    if [ "${_FLATPARK_APP_OVERRIDE_STATE_READY:-0}" != "1" ]; then
        local override_var override_marker override_value
        local overridable_vars=(APP_SRC MANIFEST UPDATE_MODE APP_REF_URL APP_ICON APP_CATEGORY APP_TAGS APP_SOURCE_URL APP_WEBSITE)
        for override_var in "${overridable_vars[@]}"; do
            override_marker="_FLATPARK_${override_var}_HAS_OVERRIDE"
            override_value="_FLATPARK_${override_var}_OVERRIDE_VALUE"
            if declare -p "$override_var" >/dev/null 2>&1; then
                declare -g "$override_marker=1"
                declare -g "$override_value=${!override_var}"
            else
                declare -g "$override_marker=0"
                declare -g "$override_value="
            fi
        done
        declare -g "_FLATPARK_APP_OVERRIDE_STATE_READY=1"
    fi

    unset APP_ID APP_NAME APP_SUMMARY APP_BRANCH APP_ARCHES APP_SRC MANIFEST UPDATE_MODE APP_REF_URL \
        APP_ICON APP_CATEGORY APP_TAGS APP_SOURCE_URL APP_WEBSITE
    local override_var override_marker override_value has_override
    local overridable_vars=(APP_SRC MANIFEST UPDATE_MODE APP_REF_URL APP_ICON APP_CATEGORY APP_TAGS APP_SOURCE_URL APP_WEBSITE)
    for override_var in "${overridable_vars[@]}"; do
        override_marker="_FLATPARK_${override_var}_HAS_OVERRIDE"
        override_value="_FLATPARK_${override_var}_OVERRIDE_VALUE"
        has_override="${!override_marker:-0}"
        if [ "$has_override" = "1" ]; then
            declare -g "$override_var=${!override_value}"
        fi
    done

    local desc
    if [ -n "${_FP_DESC_CACHE[$record]+set}" ]; then
        desc="${_FP_DESC_CACHE[$record]}"
    else
        need node
        desc="$(node "$ROOT/scripts/read-descriptor.mjs" "$record")" \
            || die "failed to read descriptor: $record"
    fi
    local _FP_ID _FP_NAME _FP_SUMMARY _FP_BRANCH _FP_MANIFEST _FP_MODE _FP_EXTENDS _FP_SHARED _FP_ARCHES \
          _FP_CATEGORY _FP_TAGS _FP_WEBSITE _FP_SOURCE_URL _FP_UPDATE_COMMAND _FP_UPDATE_AUTO \
          _FP_UPDATE_REVIEW _FP_UPDATE_MAJOR_REVIEW
    # shellcheck disable=SC1090
    eval "$desc"

    APP_ID="$_FP_ID"
    APP_NAME="$_FP_NAME"
    APP_SUMMARY="$_FP_SUMMARY"
    APP_ARCHES="$_FP_ARCHES"   # space-separated, x86_64 when the descriptor is silent
    APP_EXTENDS="$_FP_EXTENDS" # the parent app of an extension, empty for an app
    # A shared extension (build.shared) has no parent: any app that declares its
    # extension point mounts it. It builds against a stand-in that is never
    # published, kept next to it as <id>.BuildParent.yml.
    APP_SHARED="$_FP_SHARED"   # true, or empty
    APP_BUILD_PARENT="${APP_SHARED:+$app_dir/$APP_ID.BuildParent.yml}"
    [ "$APP_ID" = "$app_id" ] || die "registry id mismatch: wanted $app_id got $APP_ID"

    # Defaults compose the descriptor values; any explicit env override (captured
    # above) already won and is left untouched by these `:=` assignments.
    : "${APP_SRC:=$app_dir}"
    : "${MANIFEST:=$APP_SRC/$_FP_MANIFEST}"
    : "${APP_BRANCH:=${_FP_BRANCH:-stable}}"
    : "${UPDATE_MODE:=${_FP_MODE:-manual}}"
    : "${APP_CATEGORY:=${_FP_CATEGORY:-Apps}}"
    : "${APP_TAGS:=$_FP_TAGS}"
    : "${APP_WEBSITE:=$_FP_WEBSITE}"
    : "${APP_SOURCE_URL:=$_FP_SOURCE_URL}"
    : "${APP_REF_URL:=${REPO_URL%/}/$APP_ID.flatpakref}"
    : "${APP_ICON:=}"
    APP_UPDATE_COMMAND="$_FP_UPDATE_COMMAND"
    APP_UPDATE_AUTO="$_FP_UPDATE_AUTO"   # false: upstream sends the update PR itself
    APP_UPDATE_REVIEW="$_FP_UPDATE_REVIEW"               # why its updates wait for a tester
    APP_UPDATE_MAJOR_REVIEW="$_FP_UPDATE_MAJOR_REVIEW"   # false: a major bump still auto-merges

    local var
    for var in APP_ID APP_NAME APP_SUMMARY APP_BRANCH APP_ARCHES APP_SRC MANIFEST APP_REF_URL UPDATE_MODE; do
        [ -n "${!var-}" ] || die "app registry entry $record did not set $var"
        declare -g "$var=${!var}"
    done
    for var in APP_CATEGORY APP_TAGS APP_ICON APP_SOURCE_URL APP_WEBSITE APP_UPDATE_COMMAND APP_UPDATE_AUTO APP_UPDATE_REVIEW APP_UPDATE_MAJOR_REVIEW APP_EXTENDS \
        APP_SHARED APP_BUILD_PARENT; do
        declare -g "$var=${!var}"
    done
    unset _FP_ID _FP_NAME _FP_SUMMARY _FP_BRANCH _FP_MANIFEST _FP_MODE _FP_EXTENDS _FP_SHARED _FP_ARCHES \
          _FP_CATEGORY _FP_TAGS _FP_WEBSITE _FP_SOURCE_URL _FP_UPDATE_COMMAND _FP_UPDATE_AUTO \
          _FP_UPDATE_REVIEW _FP_UPDATE_MAJOR_REVIEW
}

# An entry's manifest, without replacing the app already loaded.
manifest_of() { ( load_app "$1"; printf '%s\n' "$MANIFEST" ); }

# True when an entry's manifest changes runtime, runtime-version or sdk between
# two git revs: its extensions then build and unpack on the new one
# (changed-apps.sh, pr-checks.yml). No grep -q: with pipefail, grep closing the
# pipe on its first match can fail the pipeline on SIGPIPE.
runtime_moved() {   # <id> <base-rev> <head-rev>
    local manifest
    manifest="$(manifest_of "$1" 2>/dev/null)" || return 1
    [ -n "$(git -C "$ROOT" diff -U0 "$2" "$3" -- "$manifest" \
        | grep -E '^[+-](runtime|runtime-version|sdk):' || true)" ]
}

# The registry ids that name this app in build.extends (only under build:,
# the way read-descriptor.mjs reads it). A shared extension (build.shared) names
# no parent and is never listed: the apps that mount it don't build it, and its
# stand-in lives in its own registry directory, so a change there rebuilds it
# like any other file of its own.
extensions_of() {
    local record
    # || true: an empty registry leaves the glob unexpanded, and with pipefail
    # awk's error would end the caller.
    { awk -v p="$1" '
        FNR == 1 { inb = 0 }
        /^[^[:space:]#]/ { inb = ($0 ~ /^build:[[:space:]]*(#.*)?$/) }
        inb && $1 == "extends:" { v = $2; gsub(/["\047]/, "", v); if (v == p) print FILENAME }' \
        "$REGISTRY_DIR"/*/flatpark.yml 2>/dev/null || true; } \
        | while IFS= read -r record; do basename "$(dirname "$record")"; done
}

# True when the loaded app (load_app) is published for the given arch.
app_has_arch() {
    case " $APP_ARCHES " in *" $1 "*) return 0 ;; esac
    return 1
}

# ---------------------------------------------------------------------------
# Signing keys. Everything is signed with EVERY key in $GNUPGHOME that can
# sign right now (a signing-capable key or subkey whose secret is present),
# not with one key picked by e-mail. Normally that is the one FlatPark key;
# during a key rotation CI imports the outgoing and the incoming subkey and
# every commit and summary carries both signatures, so clients that trust
# either key keep verifying. Dropping the outgoing secret from CI ends the
# overlap without a code change. See docs/reference/signing-key-rotation.md.
# Callers export GNUPGHOME="$GNUPGHOME_DIR" first.

# One line per signing key: "<primary fingerprint> <signing key ID>". The
# fingerprint is what callers pass to --gpg-sign; the key ID is the one gpg
# actually signs with for it (the newest usable signing subkey, or the primary
# when it has none) and so the ID `ostree show` reports for its signatures,
# which the backfill in publish-repo.sh deduplicates on. One signature per key
# is the point, so a key with several signing subkeys is still one line.
signing_keys() {
    # Candidates: primaries with at least one record that can sign — its own
    # capabilities (lowercase field 12) include s, its secret is present
    # (field 15 "#" marks a stub, like the master CI never gets) and it is not
    # expired, revoked or disabled. Each sec/ssb record is followed by its fpr.
    local fpr kid
    gpg --list-secret-keys --with-colons 2>/dev/null | awk -F: '
        $1 == "sec" || $1 == "ssb" {
            rec = $1
            ok = ($12 ~ /s/ && $15 != "#" && $2 !~ /[erd]/); next }
        $1 == "fpr" {
            if (rec == "sec") primary = $10
            if (ok && primary != "" && !(primary in seen)) { print primary; seen[primary] = 1 }
            ok = 0 }' |
    while read -r fpr; do
        # Which key signs is gpg's choice, so ask it: sign a probe and read
        # the issuer from the signature packet.
        kid="$(printf 'probe' | gpg --batch --pinentry-mode loopback --passphrase "${KEY_PASSPHRASE:-}" \
                  --local-user "$fpr" --detach-sign 2>/dev/null \
               | gpg --list-packets 2>/dev/null | grep -oE 'keyid [0-9A-F]+' | head -1 | awk '{print $2}')"
        [ -n "$kid" ] || { warn "key $fpr looks usable but cannot sign; skipped"; continue; }
        printf '%s %s\n' "$fpr" "$kid"
    done
}

# Fills the array named $1 with --gpg-sign=<fpr>... --gpg-homedir=<dir>, the
# arguments every flatpak/ostree signing call takes. Dies without a key.
signing_args() {
    local -n _sa_out="$1"; local fpr _
    _sa_out=()
    while read -r fpr _; do _sa_out+=(--gpg-sign="$fpr"); done < <(signing_keys)
    [ "${#_sa_out[@]}" -gt 0 ] || die "no signing key in $GNUPGHOME_DIR (run gen-signing-key.sh)"
    _sa_out+=(--gpg-homedir="$GNUPGHOME_DIR")
}

# Writes the public keys of the signing keys to $1 (binary keyring): what the
# summary advertises in xa.gpg-keys and the discovery files carry as GPGKey.
export_signing_pubkeys() {
    local fprs; fprs="$(signing_keys | awk '{print $1}')"
    [ -n "$fprs" ] || die "no signing key in $GNUPGHOME_DIR (run gen-signing-key.sh)"
    # shellcheck disable=SC2086  # one fingerprint per word
    gpg --export $fprs > "$1"
    [ -s "$1" ] || die "could not export the signing public keys"
}
