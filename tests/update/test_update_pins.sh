#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
use_tmp
export FLATPARK_ALLOW_FILE_PINS=1

printf 'OLD-CONTENT' > "$tmp/old.bin"
printf 'NEW-CONTENT-LONGER' > "$tmp/new.bin"
old_sha="$(sha256sum "$tmp/old.bin" | cut -d' ' -f1)"; old_size="$(wc -c < "$tmp/old.bin")"
new_sha="$(sha256sum "$tmp/new.bin" | cut -d' ' -f1)"; new_size="$(wc -c < "$tmp/new.bin")"

mk_manifest() { # <url> <sha> <size>
cat > "$tmp/manifest.yml" <<EOF
modules:
  - name: app
    sources:
      # BEGIN MANAGED EXTRA-DATA
      - type: extra-data
        filename: app.bin
        only-arches:
          - x86_64
        url: $1
        sha256: $2
        size: $3
      # END MANAGED EXTRA-DATA
EOF
}
# A complete component, not a stub: the release-writing path is expected to
# leave a valid metainfo valid, and case 5 asserts exactly that.
mk_metainfo() { # <version>
cat > "$tmp/app.metainfo.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.flatpark.up</id>
  <name>Up</name>
  <summary>A fixture component for the update-pins tests</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>MIT</project_license>
  <description><p>A fixture component used by the update-pins tests to exercise the release-writing path end to end.</p></description>
  <url type="homepage">https://flatpark.org</url>
  <launchable type="desktop-id">io.flatpark.up.desktop</launchable>
  <releases>
    <release version="$1" date="2026-01-01" />
  </releases>
</component>
EOF
}
RC=0; OUT=""
run() { # <resolver-json> -> sets RC/OUT (called directly, not piped, so globals stick)
  set +e
  OUT="$(printf '%s' "$1" | node "$ROOT/scripts/update/update-pins.mjs" "$tmp/manifest.yml" "$tmp/app.metainfo.xml")"
  RC=$?
  set -e
}

# 1) version unchanged -> exit 10, nothing rewritten (no download even attempted).
mk_manifest "file://$tmp/old.bin" "$old_sha" "$old_size"
mk_metainfo "1.0"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/old.bin"}]}' "$tmp")"
assert_eq "$RC" "10"

# 2) version bump -> exit 0, pins refreshed from the new source, release prepended.
run "$(printf '{"version":"2.0","releaseDate":"2026-02-02","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}]}' "$tmp")"
assert_eq "$RC" "0"
assert_eq "$OUT" "2.0"
assert_contains "$tmp/manifest.yml" "url: file://$tmp/new.bin"
assert_contains "$tmp/manifest.yml" "sha256: $new_sha"
assert_contains "$tmp/manifest.yml" "size: $new_size"
assert_contains "$tmp/app.metainfo.xml" "<release version=\"2.0\" date=\"2026-02-02\">"
# No notes supplied -> an empty <description>, i.e. a slot a human can still
# fill in, rather than a self-closing tag with nowhere to put anything.
assert_contains "$tmp/app.metainfo.xml" "<description></description>"
# the new release must be first (newest-first), old one retained
first_ver="$(grep -oE 'release version="[^"]*"' "$tmp/app.metainfo.xml" | head -1)"
assert_eq "$first_ver" 'release version="2.0"'
assert_contains "$tmp/app.metainfo.xml" "<release version=\"1.0\""

# 3) re-running the same resolver is now a no-op (anchor moved to 2.0).
run "$(printf '{"version":"2.0","releaseDate":"2026-02-02","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}]}' "$tmp")"
assert_eq "$RC" "10"

# 4) releaseUrl -> <url type="details">; releaseNotes written through verbatim.
run "$(printf '{"version":"3.0","releaseDate":"2026-03-03","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}],"releaseUrl":"https://example.org/r/3.0","releaseNotes":"<p>Fixed:</p>\\n<ul>\\n  <li>A &amp; B</li>\\n</ul>"}' "$tmp")"
assert_eq "$RC" "0"
assert_contains "$tmp/app.metainfo.xml" '<url type="details">https://example.org/r/3.0</url>'
assert_contains "$tmp/app.metainfo.xml" "<p>Fixed:</p>"
assert_contains "$tmp/app.metainfo.xml" "<li>A &amp; B</li>"

# 5) notes that AppStream rejects are dropped; the release (and its details
#    link) still lands, so a bad upstream fragment can never block an update.
#    Needs the validator — without it the guard is a documented no-op.
if command -v appstreamcli >/dev/null 2>&1; then
  run "$(printf '{"version":"4.0","releaseDate":"2026-04-04","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}],"releaseUrl":"https://example.org/r/4.0","releaseNotes":"<h2>nope</h2><p>unclosed"}' "$tmp")"
  assert_eq "$RC" "0"
  assert_contains "$tmp/app.metainfo.xml" '<release version="4.0" date="2026-04-04">'
  assert_contains "$tmp/app.metainfo.xml" '<url type="details">https://example.org/r/4.0</url>'
  grep -q '<h2>nope</h2>' "$tmp/app.metainfo.xml" && {
    echo "FAIL: invalid releaseNotes were written through"; exit 1; }
  appstreamcli validate "$tmp/app.metainfo.xml" >/dev/null 2>&1 \
    || { echo "FAIL: metainfo does not validate after the update"; exit 1; }
fi

# 5b) a resolver without releaseDate still gets a dated <release> (today, UTC):
#     Flatpak ignores undated releases, which leaves the app's version blank.
run "$(printf '{"version":"5.0","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}]}' "$tmp")"
assert_eq "$RC" "0"
assert_contains "$tmp/app.metainfo.xml" "<release version=\"5.0\" date=\"$(date -u +%F)\">"

# 6) per-arch payloads share a filename; `arch` picks the pin. Adding an aarch64
#    source next to an existing x86_64 pin creates a new record scoped to it and,
#    with no version anchor, leaves the unchanged x86_64 pin alone.
mk_manifest "file://$tmp/old.bin" "$old_sha" "$old_size"
mk_metainfo "1.0"
run "$(printf '{"sources":[{"filename":"app.bin","arch":"x86_64","url":"file://%s/old.bin"},{"filename":"app.bin","arch":"aarch64","url":"file://%s/new.bin"}]}' "$tmp" "$tmp")"
assert_eq "$RC" "0"
assert_eq "$(grep -c 'filename: app.bin' "$tmp/manifest.yml")" "2"
arm_block="$(awk '/- aarch64/{f=1} f' "$tmp/manifest.yml")"
case "$arm_block" in *"sha256: $new_sha"*) ;; *) echo "FAIL: aarch64 pin missing"; exit 1 ;; esac
x86_block="$(awk '/- x86_64/{f=1} /- aarch64/{f=0} f' "$tmp/manifest.yml")"
case "$x86_block" in *"sha256: $old_sha"*) ;; *) echo "FAIL: x86_64 pin changed"; exit 1 ;; esac

# 7) once a filename is pinned for two arches, a source without `arch` is
#    ambiguous and must fail rather than cross-pin.
run "$(printf '{"version":"9.0","sources":[{"filename":"app.bin","url":"file://%s/new.bin"}]}' "$tmp")"
assert_eq "$RC" "1"

# 8) same version, but upstream re-uploaded the payload in place: a source that
#    reports its size re-pins when the size drifts, adds no <release>, and is a
#    no-op once the pin matches again. Without `size` the version gate holds.
cp "$tmp/new.bin" "$tmp/recut.bin"
mk_manifest "file://$tmp/recut.bin" "$old_sha" "$old_size"
mk_metainfo "1.0"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/recut.bin"}]}' "$tmp")"
assert_eq "$RC" "10"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/recut.bin","size":%s}]}' "$tmp" "$new_size")"
assert_eq "$RC" "0"
assert_contains "$tmp/manifest.yml" "sha256: $new_sha"
assert_contains "$tmp/manifest.yml" "size: $new_size"
assert_eq "$(grep -c '<release ' "$tmp/app.metainfo.xml")" "1"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/recut.bin","size":%s}]}' "$tmp" "$new_size")"
assert_eq "$RC" "10"

# 9) same version, same size, but the source moved to another URL -> re-pinned.
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/new.bin","size":%s}]}' "$tmp" "$new_size")"
assert_eq "$RC" "0"
assert_contains "$tmp/manifest.yml" "url: file://$tmp/new.bin"

# 10) same version, same size, bytes replaced in place: only a reported sha256
#     catches it. Re-pins with no <release>, then is a no-op; a reported digest
#     the download does not match is an error. A "sha256:" prefix is accepted.
head -c "$old_size" /dev/zero > "$tmp/samesize.bin"
same_sha="$(sha256sum "$tmp/samesize.bin" | cut -d' ' -f1)"
mk_manifest "file://$tmp/samesize.bin" "$old_sha" "$old_size"
mk_metainfo "1.0"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/samesize.bin","size":%s}]}' "$tmp" "$old_size")"
assert_eq "$RC" "10"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/samesize.bin","size":%s,"sha256":"sha256:%s"}]}' "$tmp" "$old_size" "$same_sha")"
assert_eq "$RC" "0"
assert_contains "$tmp/manifest.yml" "sha256: $same_sha"
assert_eq "$(grep -c '<release ' "$tmp/app.metainfo.xml")" "1"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/samesize.bin","sha256":"%s"}]}' "$tmp" "$same_sha")"
assert_eq "$RC" "10"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","url":"file://%s/samesize.bin","sha256":"%s"}]}' "$tmp" "$old_sha")"
assert_eq "$RC" "1"

# 11) GitHub release assets: digest + size come from the releases API (served
#     here by a local stand-in), so nothing is downloaded — the URLs point at
#     github.com and would fail if fetched. Same version + changed digest ->
#     re-pinned with no <release>; a version bump pins straight from the API;
#     an asset without a digest falls back to the version gate.
gh_url="https://github.com/o/r/releases/download/v1.0/app-linux.bin"
gh_sha="$(printf '%064d' 7)"
mk_release() { # <tag> <digest-or-empty> <size>
  mkdir -p "$tmp/api/repos/o/r/releases/tags"
  local d=null; [ -n "$2" ] && d="\"sha256:$2\""
  printf '{"tag_name":"%s","assets":[{"name":"app-linux.bin","size":%s,"digest":%s}]}' "$1" "$3" "$d" \
    > "$tmp/api/repos/o/r/releases/tags/$1"
}
mkdir -p "$tmp/api"
python3 -u - "$tmp/api" >"$tmp/http.log" 2>&1 <<'PY' &
from functools import partial
from http.server import HTTPServer, SimpleHTTPRequestHandler
import sys

class API(SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get("Authorization"):
            self.send_error(403)
            return
        super().do_GET()

with HTTPServer(("127.0.0.1", 0), partial(API, directory=sys.argv[1])) as server:
    print(f"Fixture port {server.server_port}")
    server.serve_forever()
PY
http_pid=$!
trap 'kill $http_pid 2>/dev/null; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do grep -q 'port' "$tmp/http.log" && break; sleep 0.1; done
port="$(sed -n 's/.* port \([0-9]*\).*/\1/p' "$tmp/http.log" | head -n1)"
export FLATPARK_GITHUB_API="http://127.0.0.1:$port"
export GITHUB_TOKEN=fixture-token
mk_manifest "$gh_url" "$old_sha" "$old_size"
mk_metainfo "1.0"
mk_release v1.0 "$old_sha" "$old_size"
run '{"version":"1.0","sources":[{"filename":"app.bin","url":"'"$gh_url"'"}]}'
assert_eq "$RC" "10"
mk_release v1.0 "$gh_sha" "$old_size"
run '{"version":"1.0","sources":[{"filename":"app.bin","url":"'"$gh_url"'"}]}'
assert_eq "$RC" "0"
assert_contains "$tmp/manifest.yml" "sha256: $gh_sha"
assert_eq "$(grep -c '<release ' "$tmp/app.metainfo.xml")" "1"
gh_url2="https://github.com/o/r/releases/download/v2.0/app-linux.bin"
mk_release v2.0 "$new_sha" "$new_size"
run '{"version":"2.0","sources":[{"filename":"app.bin","url":"'"$gh_url2"'"}]}'
assert_eq "$RC" "0"
assert_contains "$tmp/manifest.yml" "sha256: $new_sha"
assert_contains "$tmp/manifest.yml" "size: $new_size"
mk_release v2.0 "" "$new_size"
run '{"version":"2.0","sources":[{"filename":"app.bin","url":"'"$gh_url2"'"}]}'
assert_eq "$RC" "10"
unset FLATPARK_GITHUB_API GITHUB_TOKEN

# Flow-style only-arches (`only-arches: [x86_64]`) scopes a pin like the block
# list does: a resolver naming each source's arch finds its pin, so an
# unchanged version stays a no-op instead of re-pinning everything.
cat > "$tmp/manifest.yml" <<EOF
modules:
  - name: app
    sources:
      # BEGIN MANAGED EXTRA-DATA
      - type: extra-data
        filename: app.bin
        only-arches: [x86_64]
        url: file://$tmp/old.bin
        sha256: $old_sha
        size: $old_size
      - type: extra-data
        filename: app.bin
        only-arches: ["aarch64"]
        url: file://$tmp/new.bin
        sha256: $new_sha
        size: $new_size
      # END MANAGED EXTRA-DATA
EOF
mk_metainfo "1.0"
run "$(printf '{"version":"1.0","sources":[{"filename":"app.bin","arch":"x86_64","url":"file://%s/old.bin","sha256":"%s","size":%s},{"filename":"app.bin","arch":"aarch64","url":"file://%s/new.bin","sha256":"%s","size":%s}]}' "$tmp" "$old_sha" "$old_size" "$tmp" "$new_sha" "$new_size")"
assert_eq "$RC" "10"

# Invalid resolver fields are rejected even when a digest/size shortcut would
# skip the download. Neither output file changes.
mk_manifest "file://$tmp/old.bin" "$old_sha" "$old_size"
mk_metainfo "1.0"
cp "$tmp/manifest.yml" "$tmp/before.yml"
cp "$tmp/app.metainfo.xml" "$tmp/before.xml"
for field in '"filename":"subdir/app.bin"' '"filename":"app.bin\n"' \
             '"arch":"other"' '"size":"3\n"' '"sha256":"invalid"' \
             '"url":"https://example.org/app.bin\n"' '"url":"https://127.0.0.1/app.bin"' \
             '"url":"http://example.org/app.bin"'; do
  run "$(printf '{"version":"2.0","sources":[{"filename":"app.bin","url":"https://example.org/app.bin","sha256":"%s","size":3,%s}]}' "$new_sha" "$field")"
  assert_eq "$RC" "1"
  cmp "$tmp/before.yml" "$tmp/manifest.yml"
  cmp "$tmp/before.xml" "$tmp/app.metainfo.xml"
done

unset FLATPARK_ALLOW_FILE_PINS
run "$(printf '{"version":"2.0","sources":[{"filename":"app.bin","url":"file://%s/new.bin","sha256":"%s","size":3}]}' "$tmp" "$new_sha")"
assert_eq "$RC" "1"

# Versions containing a dollar sign are inserted literally into the XML.
run "$(printf '{"version":"2.0$1","sources":[{"filename":"Antigravity IDE.tar.gz","url":"https://example.org/app.bin","sha256":"%s","size":3}]}' "$new_sha")"
assert_eq "$RC" "0"
assert_contains "$tmp/app.metainfo.xml" 'version="2.0$1"'
assert_contains "$tmp/manifest.yml" 'filename: Antigravity IDE.tar.gz'

echo "test_update_pins: PASS"
