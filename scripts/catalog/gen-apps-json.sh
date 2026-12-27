#!/usr/bin/env bash
# Registry -> catalog.json + base apps/<id>.json (+ icons): resolves the config
# and the app ids, then hands both to gen-apps-json.mjs, which does the work in
# one node process.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
. "$ROOT/scripts/lib/common.sh"
load_config "$ROOT"
need node

: "${SITE_DIR:=$ROOT/site}"
: "${DATA_DIR:=$SITE_DIR/public}"
: "${CATALOG_FILE:=$DATA_DIR/catalog.json}"
: "${APPS_DATA_DIR:=$DATA_DIR/apps}"
: "${ICONS_DIR:=$DATA_DIR/icons}"

apps=()
while IFS= read -r app_id; do
    apps+=("$app_id")
done < <("$ROOT/scripts/registry/scan-registry.sh" --ids "$@")
[ "${#apps[@]}" -gt 0 ] || die "registry scan returned no apps"

REGISTRY_DIR="$REGISTRY_DIR" CATALOG_FILE="$CATALOG_FILE" APPS_DATA_DIR="$APPS_DATA_DIR" \
    ICONS_DIR="$ICONS_DIR" REPO_URL="$REPO_URL" REPO_FILE_URL="$REPO_FILE_URL" \
    REPO_TITLE="$REPO_TITLE" REPO_COMMENT="$REPO_COMMENT" REPO_HOMEPAGE="$REPO_HOMEPAGE" \
    REMOTE_NAME="$REMOTE_NAME" RUNTIME_REMOTE_NAME="$RUNTIME_REMOTE_NAME" \
    RUNTIME_REPO_URL="$RUNTIME_REPO_URL" PACKAGING_REPO_URL="$PACKAGING_REPO_URL" \
    PACKAGING_BRANCH="$PACKAGING_BRANCH" \
    node "$ROOT/scripts/catalog/gen-apps-json.mjs" "${apps[@]}"
