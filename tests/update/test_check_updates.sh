#!/usr/bin/env bash
# check-updates.sh resolves several apps at once (UPDATE_JOBS) but must still
# report them as a serial sweep would: the changed ids, FAILED_OUT and
# RESOLVED_OUT in registry order, and a failing resolver recorded while the
# rest carry on.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
use_tmp
export FLATPARK_ALLOW_FILE_PINS=1
reg="$tmp/registry"

printf 'OLD' > "$tmp/old.bin"; printf 'NEW-PAYLOAD' > "$tmp/new.bin"
old_sha="$(sha256sum "$tmp/old.bin" | cut -d' ' -f1)"

# mk_app <id> <resolver body>: an extra-data app pinned to old.bin at 1.0.
mk_app() {
    local id="$1" d="$reg/$1"
    mkdir -p "$d"
    cat > "$d/flatpark.yml" <<EOF
id: $id
name: $id
summary: A fixture app for the check-updates tests
build:
  manifest: $id.yml
  branch: stable
  mode: extra-data
update:
  command: ./resolve-update.sh
EOF
    cat > "$d/$id.yml" <<EOF
id: $id
runtime: org.freedesktop.Platform
runtime-version: '25.08'
modules:
  - name: app
    sources:
      # BEGIN MANAGED EXTRA-DATA
      - type: extra-data
        filename: app.bin
        only-arches:
          - x86_64
        url: file://$tmp/old.bin
        sha256: $old_sha
        size: 3
      # END MANAGED EXTRA-DATA
EOF
    cat > "$d/$id.metainfo.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>$id</id>
  <releases>
    <release version="1.0" date="2026-01-01" />
  </releases>
</component>
EOF
    printf '#!/usr/bin/env bash\n%s\n' "$2" > "$d/resolve-update.sh"
    chmod +x "$d/resolve-update.sh"
}

up_to_date="echo '{\"version\":\"1.0\",\"sources\":[{\"filename\":\"app.bin\",\"url\":\"file://$tmp/old.bin\"}]}'"
bumped="echo '{\"version\":\"2.0\",\"releaseDate\":\"2026-02-02\",\"sources\":[{\"filename\":\"app.bin\",\"url\":\"file://$tmp/new.bin\"}]}'"

# Registry order is alphabetical. The slow ones come first, so a run that
# merged in completion order would print them last.
mk_app io.flatpark.A1Slow "sleep 2; $bumped"
mk_app io.flatpark.A2Slow "sleep 2; $up_to_date"
mk_app io.flatpark.B3Fails "echo 'boom: upstream API said no' >&2; exit 3"
mk_app io.flatpark.C4Fast "$bumped"
mk_app io.flatpark.D5Fast "$up_to_date"

start=$SECONDS
set +e
ids="$(REGISTRY_DIR="$reg" FAILED_OUT="$tmp/failed.tsv" RESOLVED_OUT="$tmp/resolved.tsv" UPDATE_JOBS=4 \
       "$ROOT/scripts/update/check-updates.sh" 2>"$tmp/log")"
rc=$?
set -e
took=$((SECONDS - start))
[ "$rc" = 0 ] || { echo "FAIL: check-updates exited $rc"; cat "$tmp/log"; exit 1; }

assert_eq "$(printf "%s\n" "$ids" | tr "\n" " ")" "io.flatpark.A1Slow io.flatpark.C4Fast "
assert_eq "$(cut -f1 "$tmp/resolved.tsv" | tr '\n' ' ')" \
    "io.flatpark.A1Slow io.flatpark.A2Slow io.flatpark.C4Fast io.flatpark.D5Fast "
assert_eq "$(cut -f1 "$tmp/failed.tsv")" "io.flatpark.B3Fails"
grep -qF 'boom: upstream API said no' "$tmp/failed.tsv" || { echo "FAIL: failure reason not recorded"; cat "$tmp/failed.tsv"; exit 1; }
grep -qF "url: file://$tmp/new.bin" "$reg/io.flatpark.C4Fast/io.flatpark.C4Fast.yml" || { echo "FAIL: C4Fast pin not rewritten"; exit 1; }
# Two 2 s resolvers side by side; a serial sweep takes 4 s or more.
[ "$took" -lt 4 ] || { echo "FAIL: resolvers did not run in parallel (${took}s)"; exit 1; }
# The log keeps registry order too: each app's lines together, A1 before D5.
a1="$(grep -n 'io.flatpark.A1Slow: resolving' "$tmp/log" | cut -d: -f1)"
d5="$(grep -n 'io.flatpark.D5Fast: resolving' "$tmp/log" | cut -d: -f1)"
[ "$a1" -lt "$d5" ] || { echo "FAIL: log not in registry order"; cat "$tmp/log"; exit 1; }

echo "ok test_check_updates"
