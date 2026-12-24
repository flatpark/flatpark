#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
load_app "${1:?usage: build-app.sh <app-id>}"
need flatpak; need gpg
need_flatpak_builder
export GNUPGHOME="$GNUPGHOME_DIR"
[ -f "$MANIFEST" ] || die "manifest not found: $MANIFEST"
# Each arch is built natively on its own machine (CI has an arm runner), so the
# target is the host's arch. An app that does not list it in build.arches has
# never been reviewed for it, and its extra-data may not even have a pin there.
arch="$(flatpak --default-arch)"
app_has_arch "$arch" || die "$APP_ID is not published for $arch (build.arches: $APP_ARCHES)"
signing_args sign
mkdir -p "$OUT_DIR"
build_dir="$OUT_DIR/build-$APP_ID"
state_dir="$OUT_DIR/flatpak-builder-state"
# Every path the builder touches has to be reachable from inside its sandbox.
assert_builder_visible "$MANIFEST" "$OUT_DIR" "$GNUPGHOME_DIR" "$REPO_DIR"

args=(--force-clean --repo="$REPO_DIR" --default-branch="$APP_BRANCH"
      --state-dir="$state_dir"
      "${sign[@]}")
# rofiles-fuse needs /dev/fuse and a mount; the sandboxed builder has neither,
# and the host's /dev/fuse says nothing about what is inside the sandbox. On the
# host it stays the optimization it always was.
if have_host_flatpak_builder; then
    [ -e /dev/fuse ] || args+=(--disable-rofiles-fuse)
else
    args+=(--disable-rofiles-fuse)
fi
if [ -n "${RUNTIME_REPO_URL:-}" ]; then
    flatpak --user remote-add --if-not-exists --from "$RUNTIME_REMOTE_NAME" "$RUNTIME_REPO_URL" || true
    args+=(--install-deps-from="$RUNTIME_REMOTE_NAME" --user)
fi

if [ -n "$APP_EXTENDS" ]; then
    trap '"$ROOT/scripts/build/install-parent-skeleton.sh" --remove "$APP_EXTENDS"' EXIT
    "$ROOT/scripts/build/install-parent-skeleton.sh" "$APP_EXTENDS"
elif [ -n "$APP_SHARED" ]; then
    # A shared extension builds against the stand-in kept next to it. Like a
    # parent's stand-in it is installed from a throwaway repo, never exported
    # to $REPO_DIR, and removed when the build ends.
    [ -f "$APP_BUILD_PARENT" ] || die "shared extension without its stand-in: $APP_BUILD_PARENT"
    trap '"$ROOT/scripts/build/install-parent-skeleton.sh" --remove --manifest "$APP_BUILD_PARENT"' EXIT
    "$ROOT/scripts/build/install-parent-skeleton.sh" --manifest "$APP_BUILD_PARENT"
fi

flatpak_builder --cwd="$APP_SRC" --env=GNUPGHOME="$GNUPGHOME_DIR" -- \
    "${args[@]}" "$build_dir" "$MANIFEST"
log "built $APP_ID into $REPO_DIR"
