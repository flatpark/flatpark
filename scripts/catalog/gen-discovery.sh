#!/usr/bin/env bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
load_app "${1:?usage: gen-discovery.sh <app-id>}"
need gpg; need base64
export GNUPGHOME="$GNUPGHOME_DIR"
mkdir -p "$OUT_DIR" "$REPO_DIR"
# The public keys of the signing keys: both during a key rotation, so a new
# user trusts the incoming key from the start (signing_keys in lib/common.sh).
pubkeys="$(mktemp)"; trap 'rm -f "$pubkeys"' EXIT
export_signing_pubkeys "$pubkeys"
gpgkey_b64="$(base64 -w0 < "$pubkeys")"

repo_file="$REPO_DIR/flatpark.flatpakrepo"
ref_file="$REPO_DIR/$APP_ID.flatpakref"

cat > "$repo_file" <<EOF
[Flatpak Repo]
Title=$REPO_TITLE
Url=$REPO_URL
Homepage=$REPO_HOMEPAGE
Icon=$REPO_ICON
Comment=$REPO_COMMENT
GPGKey=$gpgkey_b64
EOF

# An extension is a runtime ref, so a flatpakref to it has to say so.
is_runtime=false
[ -z "$APP_EXTENDS$APP_SHARED" ] || is_runtime=true

# SuggestRemoteName pins the auto-added remote to our canonical name; without
# it flatpak derives one from the ref (e.g. "tabby-origin") and every
# documented `flatpak install flatpark <id>` command misses for that user.
cat > "$ref_file" <<EOF
[Flatpak Ref]
Name=$APP_ID
Branch=$APP_BRANCH
Title=$APP_NAME
Url=$REPO_URL
SuggestRemoteName=$REMOTE_NAME
RuntimeRepo=$RUNTIME_REPO_URL
GPGKey=$gpgkey_b64
IsRuntime=$is_runtime
EOF
cp "$repo_file" "$OUT_DIR/flatpark.flatpakrepo"
cp "$ref_file" "$OUT_DIR/$APP_ID.flatpakref"
log "wrote flatpark.flatpakrepo and $APP_ID.flatpakref"
