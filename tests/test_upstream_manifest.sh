#!/usr/bin/env bash
# The upstream-manifest diff reports a new permission or helper module and
# stays quiet for a difference the package manifest marks with FLATPARK_DROP /
# FLATPARK_ADD, or the descriptor accepts for a module.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"
CHECK=(node "$ROOT/scripts/check-upstream-manifests.mjs")
AUDIT=(node "$ROOT/scripts/audit-descriptor.mjs")

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

app="$tmp/registry/com.example.App"
mkdir -p "$app"

cat >"$app/flatpark.yml" <<'EOF'
id: com.example.App
name: Example
summary: A test app
source_url: https://github.com/example/app
build:
  manifest: com.example.App.yml
upstream:
  manifest: packaging/com.example.App.yml
  accept_missing_modules: []
EOF

cat >"$app/com.example.App.yml" <<'EOF'
id: com.example.App
finish-args:
  - --socket=wayland
  - --device=dri
  # FLATPARK_DROP: Update checks stay opt-in.
  # - --share=network
modules:
  - name: helper
    sources:
      - type: archive
        url: https://example.com/helper-1.tar.gz
        sha256: aaaa
  - name: app
    sources:
      - type: extra-data
        url: https://example.com/app-1.tar.gz
EOF

cat >"$tmp/upstream.yml" <<'EOF'
id: com.example.App
finish-args:
  - --device=dri
  - --socket=wayland
  - --share=network
  - --socket=cups   # the print dialog
  - "--talk-name=org.example.Quoted" # quoted, with a comment
modules:
  - name: helper
    sources:
      - type: archive
        url: https://example.com/helper-2.tar.gz
        sha256: bbbb
  - name: cups-client
    sources:
      - type: archive
        url: https://example.com/cups.tar.gz
  - name: app
    sources:
      - type: dir
        path: ../..
      - type: git
        url: https://example.com/translations.git
EOF

run() {
  "${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.yml" >"$tmp/out" 2>"$tmp/err"
  echo $?
}

rc="$(run)"
assert_eq "$rc" "1"
grep -qxF '  missing-permission --socket=cups' "$tmp/out" || { echo "FAIL: cups permission not reported without its comment"; cat "$tmp/out"; exit 1; }
grep -qxF '  missing-permission --talk-name=org.example.Quoted' "$tmp/out" || { echo "FAIL: quoted permission with a comment"; cat "$tmp/out"; exit 1; }
grep -qF 'missing-permission --share=network' "$tmp/out" && { echo "FAIL: accepted network permission was reported"; exit 1; }
grep -qF 'missing-module cups-client' "$tmp/out" || { echo "FAIL: cups-client module not reported"; exit 1; }
grep -qF 'module-source helper' "$tmp/out" || { echo "FAIL: helper archive move not reported"; exit 1; }
grep -qF 'module-source app' "$tmp/out" && { echo "FAIL: the app module archive was compared"; exit 1; }
grep -qF 'extra-permission' "$tmp/out" && { echo "FAIL: shared permissions were reported as extra"; exit 1; }

# Recording the remaining differences makes the check quiet.
cat >"$app/flatpark.yml" <<'EOF'
id: com.example.App
name: Example
summary: A test app
source_url: https://github.com/example/app
build:
  manifest: com.example.App.yml
upstream:
  manifest: packaging/com.example.App.yml
  accept_missing_modules:
    - cups-client
EOF
# And the helper tarball is the one upstream pins.
cat >"$app/com.example.App.yml" <<'EOF'
id: com.example.App
finish-args:
  - --socket=wayland
  - --device=dri
  # FLATPARK_DROP: Update checks stay opt-in; printing and the quoted name
  # are not needed by this build.
  # - --share=network
  # - --socket=cups
  # - --talk-name=org.example.Quoted
modules:
  - name: helper
    sources:
      - type: archive
        url: https://example.com/helper-2.tar.gz
        sha256: aaaa
  - name: app
    sources:
      - type: extra-data
        url: https://example.com/app-1.tar.gz
EOF
rc="$(run)"
assert_eq "$rc" "0"
grep -qF 'ok com.example.App' "$tmp/out" || { echo "FAIL: expected a quiet result"; cat "$tmp/out"; exit 1; }

# FLATPARK_ADD covers a finish-arg upstream does not grant; once upstream
# grants it (or stops granting a dropped one) the directive is stale.
cp "$app/com.example.App.yml" "$tmp/quiet.yml"
cp "$tmp/upstream.yml" "$tmp/upstream-quiet.yml"
sed -i 's|^  - --device=dri$|&\n  # FLATPARK_ADD: The tray icon.\n  - --talk-name=org.kde.StatusNotifierWatcher|' "$app/com.example.App.yml"
rc="$(run)"
assert_eq "$rc" "0"
grep -qF 'ok com.example.App' "$tmp/out" || { echo "FAIL: FLATPARK_ADD not accepted"; cat "$tmp/out"; exit 1; }
sed -i 's|^  - --device=dri$|&\n  - --talk-name=org.kde.StatusNotifierWatcher|; /^  - --share=network$/d' "$tmp/upstream.yml"
rc="$(run)"
assert_eq "$rc" "1"
grep -qxF '  stale-directive FLATPARK_ADD: --talk-name=org.kde.StatusNotifierWatcher' "$tmp/out" || { echo "FAIL: stale FLATPARK_ADD not reported"; cat "$tmp/out"; exit 1; }
grep -qxF '  stale-directive FLATPARK_DROP: --share=network' "$tmp/out" || { echo "FAIL: stale FLATPARK_DROP not reported"; cat "$tmp/out"; exit 1; }
cp "$tmp/upstream-quiet.yml" "$tmp/upstream.yml"

# A malformed directive is an error, not an ordinary comment.
sed 's|# FLATPARK_DROP: Update|# FLATPARK-DROP: Update|' "$tmp/quiet.yml" >"$app/com.example.App.yml"
rc="$(run)"
assert_eq "$rc" "1"
grep -qF 'malformed directive' "$tmp/out" || { echo "FAIL: malformed directive not reported"; cat "$tmp/out"; exit 1; }
cp "$tmp/quiet.yml" "$app/com.example.App.yml"

# An upstream .json manifest, comments and all, is read the same way.
cat >"$tmp/upstream.json" <<'EOF'
{
    "app-id": "com.example.App",
    // flatpak-builder accepts comments in JSON
    "finish-args": [
        "--device=dri",
        "--socket=wayland",
        "--share=network",
        "--socket=cups",
        "--talk-name=org.freedesktop.secrets"
    ],
    /* the helper is pinned the same as ours */
    "modules": [
        {
            "name": "helper",
            "sources": [ { "type": "archive", "url": "https://example.com/helper-2.tar.gz", "sha256": "bbbb" } ]
        },
        "shared-modules/glu/glu-9.json",
        { "name": "app", "sources": [ { "type": "dir", "path": "../.." } ] }
    ]
}
EOF
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" >"$tmp/out" 2>"$tmp/err"
assert_eq "$?" "1"
grep -qF 'missing-permission --talk-name=org.freedesktop.secrets' "$tmp/out" || { echo "FAIL: JSON finish-args not read"; cat "$tmp/out" "$tmp/err"; exit 1; }
grep -qxF '  missing-module glu-9' "$tmp/out" || { echo "FAIL: JSON string module not read by its file name"; cat "$tmp/out"; exit 1; }
grep -qF 'module-source helper' "$tmp/out" && { echo "FAIL: JSON helper archive URL not read"; cat "$tmp/out"; exit 1; }
grep -qF 'missing-permission --socket=cups' "$tmp/out" && { echo "FAIL: accepted permission reported from JSON"; exit 1; }

printf '{ "finish-args": [ "--share=network", ] }\n' >"$tmp/broken.json"
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/broken.json" >"$tmp/out" 2>"$tmp/err"
assert_eq "$?" "1"
grep -qF 'error upstream manifest is not valid JSON' "$tmp/out" || { echo "FAIL: broken JSON not reported"; cat "$tmp/out" "$tmp/err"; exit 1; }

# config/upstream-manifest-filter.yml: a rule for every app, and one scoped by app-id
# glob that does not cover com.example.App.
cat >"$tmp/filter.yml" <<'EOF'
missing_permissions:
  # every package
  - permission: --talk-name=org.freedesktop.secrets
  - permission: --socket=cups
    apps: [com.other.*]
  - permission: --talk-name=org.example.Quoted
    apps:
      - com.example.*
extra_permissions: []
EOF
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" --filter-file "$tmp/filter.yml" >"$tmp/out" 2>"$tmp/err"
grep -qF 'org.freedesktop.secrets' "$tmp/out" && { echo "FAIL: permission in the filter reported"; cat "$tmp/out"; exit 1; }
grep -qxF '  missing-permission --socket=cups' "$tmp/out" && { echo "FAIL: cups is dropped in the manifest, still reported"; cat "$tmp/out"; exit 1; }
sed -i '/^  # - --socket=cups$/d' "$app/com.example.App.yml"
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" --filter-file "$tmp/filter.yml" >"$tmp/out" 2>"$tmp/err"
grep -qxF '  missing-permission --socket=cups' "$tmp/out" || { echo "FAIL: a rule scoped to other apps hid cups"; cat "$tmp/out"; exit 1; }
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" --filter-file /nonexistent >"$tmp/out" 2>"$tmp/err"
grep -qF 'missing-permission --talk-name=org.freedesktop.secrets' "$tmp/out" || { echo "FAIL: without the filter file secrets should be reported"; cat "$tmp/out"; exit 1; }

# A `*` in a filter permission is a glob: `--env=*` under extra_permissions
# hides the variables this package sets, not one upstream sets.
cp "$app/com.example.App.yml" "$tmp/ours.bak"
sed -i 's|^  - --device=dri$|  - --device=dri\n  - --env=FOO_LOCALEDIR=/app/extra/share/locale|' "$app/com.example.App.yml"
sed -i 's|"--device=dri",|"--device=dri", "--env=UPSTREAM_ONLY=1",|' "$tmp/upstream.json"
printf 'extra_permissions:\n  - permission: --env=*\n' >"$tmp/filter-env.yml"
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" --filter-file /nonexistent >"$tmp/out" 2>"$tmp/err"
grep -qxF '  extra-permission --env=FOO_LOCALEDIR=/app/extra/share/locale' "$tmp/out" || { echo "FAIL: our --env not reported without the filter"; cat "$tmp/out"; exit 1; }
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.App --upstream-file "$tmp/upstream.json" --filter-file "$tmp/filter-env.yml" >"$tmp/out" 2>"$tmp/err"
grep -qF 'extra-permission --env=' "$tmp/out" && { echo "FAIL: --env=* glob did not hide our variable"; cat "$tmp/out"; exit 1; }
grep -qxF '  missing-permission --env=UPSTREAM_ONLY=1' "$tmp/out" || { echo "FAIL: upstream's variable hidden by the extra glob"; cat "$tmp/out"; exit 1; }
cp "$tmp/ours.bak" "$app/com.example.App.yml"

# A package with no upstream: block is not checked.
mkdir -p "$tmp/registry/com.example.Other"
cat >"$tmp/registry/com.example.Other/flatpark.yml" <<'EOF'
id: com.example.Other
name: Other
summary: Not followed
build:
  manifest: com.example.Other.yml
EOF
"${CHECK[@]}" --registry "$tmp/registry" --app com.example.Other >"$tmp/out"
assert_eq "$?" "0"
grep -qF 'no package names an upstream manifest' "$tmp/out" || { echo "FAIL: unconfigured app was checked"; cat "$tmp/out"; exit 1; }

# The descriptor gate rejects a path that could leave the upstream repo.
fix="$(mktemp -d)"
cp "$ROOT/tests/fixtures/audit/good/flatpark.yml" "$ROOT/tests/fixtures/audit/good/manifest.yml" "$ROOT/tests/fixtures/audit/good/com.example.App.svg" "$fix/"
cat >>"$fix/flatpark.yml" <<'EOF'
source_url: https://github.com/example/app
upstream:
  manifest: ../outside.yml
EOF
out="$("${AUDIT[@]}" "$fix/flatpark.yml" 2>&1)"
rc=$?
rm -rf "$fix"
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'upstream.manifest' || { echo "FAIL: bad manifest path not rejected"; printf '%s\n' "$out"; exit 1; }

# A .json manifest path is accepted.
fix="$(mktemp -d)"
cp "$ROOT/tests/fixtures/audit/good/flatpark.yml" "$ROOT/tests/fixtures/audit/good/manifest.yml" "$ROOT/tests/fixtures/audit/good/com.example.App.svg" "$fix/"
cat >>"$fix/flatpark.yml" <<'EOF'
source_url: https://github.com/example/app
upstream:
  manifest: build-aux/com.example.App.json
EOF
out="$("${AUDIT[@]}" "$fix/flatpark.yml" 2>&1)"
rc=$?
rm -rf "$fix"
printf '%s' "$out" | grep -qF 'upstream.manifest' && { echo "FAIL: .json manifest path rejected"; printf '%s\n' "$out"; exit 1; }

# The gate rejects the old descriptor accept lists for permissions, and a
# directive in a package that does not follow an upstream manifest.
fix="$(mktemp -d)"
cp "$ROOT/tests/fixtures/audit/good/flatpark.yml" "$ROOT/tests/fixtures/audit/good/manifest.yml" "$ROOT/tests/fixtures/audit/good/com.example.App.svg" "$fix/"
cp "$fix/flatpark.yml" "$fix/plain.yml"
printf 'source_url: https://github.com/example/app\nupstream:\n  manifest: app.yml\n  accept_missing_permissions:\n    - --share=network\n' >>"$fix/flatpark.yml"
out="$("${AUDIT[@]}" "$fix/flatpark.yml" 2>&1)"
rc=$?
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'FLATPARK_DROP' || { echo "FAIL: old accept list not pointed at FLATPARK_DROP"; printf '%s\n' "$out"; exit 1; }
cp "$fix/plain.yml" "$fix/flatpark.yml"
sed -i 's|^  - --socket=wayland$|&\n  # FLATPARK_ADD: Not compared with anything.\n  - --share=network|' "$fix/manifest.yml"
out="$("${AUDIT[@]}" "$fix/flatpark.yml" 2>&1)"
rc=$?
rm -rf "$fix"
assert_eq "$rc" "1"
printf '%s' "$out" | grep -qF 'set upstream.manifest' || { echo "FAIL: directive without upstream.manifest accepted"; printf '%s\n' "$out"; exit 1; }

echo "ok test_upstream_manifest"
