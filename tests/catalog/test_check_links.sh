#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

use_tmp
data="$tmp/data"; mkdir -p "$data/apps"

# Exercise the production DNS and redirect checks with a simulated transport.
node --input-type=module - "$ROOT/scripts/lib/public-http.mjs" "$ROOT/scripts/update/download-resolver-metadata.mjs" <<'JS'
import assert from 'node:assert/strict';
import dns from 'node:dns';
import http from 'node:http';
import https from 'node:https';
import { EventEmitter } from 'node:events';
import { syncBuiltinESMExports } from 'node:module';
import { Readable } from 'node:stream';

const connected = [];
let rebindLookups = 0;
dns.lookup = (host, options, done) => {
  assert.equal(options.all, true);
  const internal = { address: '127.0.0.1', family: 4 };
  const publicAddress = { address: '93.184.216.34', family: 4 };
  const privateOnly = host === 'internal.example' || (host === 'rebind.example' && ++rebindLookups > 1);
  done(null, privateOnly ? [internal] : [internal, publicAddress]);
};
http.request = (url, options, receive) => {
  const request = new EventEmitter();
  request.end = () => options.lookup(url.hostname, { all: true }, (error, addresses) => {
    if (error) return request.emit('error', error);
    assert.deepEqual(addresses.map(({ address }) => address), ['93.184.216.34']);
    connected.push(url.pathname);
    if (url.pathname.startsWith('/range')) assert.equal(options.headers.range, 'bytes=0-127');
    const location = {
      '/redirect': '/ok',
      '/internal': 'http://internal.example/',
      '/downgrade': 'http://upstream.example/ok',
      '/range-redirect': '/range-ok',
      '/range-internal': 'https://internal.example/',
      '/rebind': '/ok',
    }[url.pathname];
    const response = Readable.from([Buffer.from('ok')]);
    response.statusCode = location ? 302 : 200;
    response.headers = location ? { location } : {};
    receive(response);
  });
  return request;
};
https.request = http.request;
syncBuiltinESMExports();
const { fetchPublic, publicUrl } = await import(process.argv[2]);
assert.throws(() => publicUrl('file:///fixture'), { code: 'ERR_NON_PUBLIC_URL' });
for (const host of ['127.1', '169.254.1.1', '[::1]', '[::ffff:127.0.0.1]', '[fd00::1]']) {
  assert.throws(() => publicUrl(`http://${host}/`), { code: 'ERR_NON_PUBLIC_URL' });
}
const result = await fetchPublic('http://upstream.example/redirect');
assert.equal(result.url, 'http://upstream.example/ok');
assert.equal(await result.text(), 'ok');
await assert.rejects(fetchPublic('http://upstream.example/internal'), { code: 'ERR_NON_PUBLIC_URL' });
await assert.rejects(fetchPublic('https://upstream.example/downgrade', { httpsOnly: true }), { code: 'ERR_NON_PUBLIC_URL' });
const range = { httpsOnly: true, rangeEnd: 127 };
assert.equal(await (await fetchPublic('https://upstream.example/range-redirect', range)).text(), 'ok');
await assert.rejects(fetchPublic('https://upstream.example/range-internal', range), { code: 'ERR_NON_PUBLIC_URL' });
await assert.rejects(fetchPublic('https://upstream.example/range-ok', { rangeEnd: -1 }), RangeError);
await assert.rejects(fetchPublic('https://rebind.example/rebind', range), { code: 'ERR_NON_PUBLIC_URL' });
assert.deepEqual(connected, ['/redirect', '/ok', '/internal', '/downgrade', '/range-redirect', '/range-ok', '/range-internal', '/rebind']);
const metadataCli = process.argv[3];
process.argv.splice(2, 2, 'https://upstream.example/range-ok', '1', '128');
await assert.rejects(import(metadataCli), /resolver metadata exceeds 1 bytes/);
JS

# App with no external URLs -> nothing to check.
cat > "$data/apps/io.flatpark.NoLinks.json" <<'EOF'
{ "id": "io.flatpark.NoLinks", "name": "No Links", "screenshots": [], "website": "", "urls": { "bugtracker": "https://github.com/flatpark/flatpark/issues/new?template=1-bug.yml&title=%5BBug%5D+io.flatpark.NoLinks%3A+&app=io.flatpark.NoLinks" }, "sourceUrl": "" }
EOF
# NoLinks' bugtracker is FlatPark's own form: skipped, so checked stays 1 below.
# App with one dead URL (blocked loopback destination) -> exercises the broken path
# hermetically, no external network.
cat > "$data/apps/io.flatpark.BadLink.json" <<'EOF'
{ "id": "io.flatpark.BadLink", "name": "Bad Link", "screenshots": [{ "url": "http://127.0.0.1:9/missing.png" }], "website": "", "urls": {}, "sourceUrl": "" }
EOF

# Broken link present -> exit 1, broken count 1.
set +e
out="$(FLATPARK_DATA_DIR="$data" LINK_CHECK_TIMEOUT_MS=2000 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 with a dead link, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.checked!==1||d.broken!==1||d.results[0].error!=="ERR_NON_PUBLIC_URL"){console.error("checked="+d.checked+" broken="+d.broken);process.exit(1)}'

rm "$data/apps/io.flatpark.BadLink.json"
export NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--import=\"$ROOT/tests/lib/loopback-http.mjs\""

# A transport-level error (connection reset) is retried before it is believed,
# and a host on the soft-OK list is waived entirely. A local server that resets
# every connection produces ECONNRESET without leaving the machine; it logs one
# line per connection so the retries are observable rather than assumed.
cat > "$tmp/reset-server.mjs" <<'EOF'
import { createServer } from 'node:net';
import { appendFileSync, writeFileSync } from 'node:fs';
const log = process.argv[2];
writeFileSync(log, '');
const srv = createServer((s) => { appendFileSync(log, 'conn\n'); s.destroy(); });
srv.listen(0, '127.0.0.1', () => console.log(srv.address().port));
EOF
# Read the port the server chose, keep it running in the background.
node "$tmp/reset-server.mjs" "$tmp/conns" > "$tmp/port" &
srv_pid=$!
trap 'kill "$srv_pid" 2>/dev/null || true; rm -rf "$tmp"' EXIT
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port="$(cat "$tmp/port")"
[ -n "$port" ] || { echo "FAIL: reset server did not report a port"; exit 1; }

cat > "$data/apps/io.flatpark.Reset.json" <<EOF
{ "id": "io.flatpark.Reset", "name": "Reset", "screenshots": [], "website": "http://127.0.0.1:$port/", "urls": {}, "sourceUrl": "" }
EOF

# No retries: still broken, and the probe opens 2 connections (HEAD, then GET).
set +e
out="$(FLATPARK_DATA_DIR="$data" LINK_CHECK_RETRIES=0 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 on a reset connection, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==1){console.error("broken="+d.broken);process.exit(1)}'
base="$(wc -l < "$tmp/conns")"

# Two retries: the same URL is probed again, so strictly more connections.
: > "$tmp/conns"
set +e
FLATPARK_DATA_DIR="$data" LINK_CHECK_RETRIES=2 node "$ROOT/site/tools/check-links.mjs" >/dev/null
set -e
retried="$(wc -l < "$tmp/conns")"
[ "$retried" -gt "$base" ] || { echo "FAIL: retries did not re-probe ($retried <= $base)"; exit 1; }

# Same failure on a soft-OK host -> reachable-but-skipped warning, exit 0.
out="$(FLATPARK_DATA_DIR="$data" LINK_CHECK_RETRIES=0 LINK_CHECK_SOFT_OK_HOSTS=127.0.0.1 \
  node "$ROOT/site/tools/check-links.mjs" --json)"
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==0||d.warned!==1){console.error("broken="+d.broken+" warned="+d.warned);process.exit(1)}'

# A refused connection means the host answered and the port is closed, so it is
# not in NET_ERRORS: the soft-OK list must not waive it.
kill "$srv_pid" 2>/dev/null; wait "$srv_pid" 2>/dev/null || true
cat > "$data/apps/io.flatpark.Reset.json" <<'EOF'
{ "id": "io.flatpark.Reset", "name": "Reset", "screenshots": [], "website": "http://127.0.0.1:9/gone", "urls": {}, "sourceUrl": "" }
EOF
set +e
FLATPARK_DATA_DIR="$data" LINK_CHECK_RETRIES=0 LINK_CHECK_SOFT_OK_HOSTS=127.0.0.1 \
  node "$ROOT/site/tools/check-links.mjs" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: refused connection on a soft-OK host should stay broken, got $rc"; exit 1; }

# All-clean data dir -> exit 0.
rm "$data/apps/io.flatpark.Reset.json"
assert_ok env FLATPARK_DATA_DIR="$data" node "$ROOT/site/tools/check-links.mjs"

# Extra-data pins (LINK_CHECK_EXTRA_DATA): a pin must answer AND still be the
# pinned size. A local server serves a 10-byte payload, gzipped when the client
# allows it, so a size read off a compressed response would be caught too.
cat > "$tmp/pin-server.mjs" <<'EOF'
import { createServer } from 'node:http';
import { gzipSync } from 'node:zlib';
const body = Buffer.from('0123456789');
const srv = createServer((req, res) => {
  if (req.url !== '/payload.bin') { res.writeHead(404); return res.end(); }
  const gz = /gzip/.test(req.headers['accept-encoding'] || '');
  const out = gz ? gzipSync(body) : body;
  res.writeHead(200, { 'content-length': out.length, ...(gz ? { 'content-encoding': 'gzip' } : {}) });
  res.end(req.method === 'HEAD' ? undefined : out);
});
srv.listen(0, '127.0.0.1', () => console.log(srv.address().port));
EOF
: > "$tmp/port"
node "$tmp/pin-server.mjs" > "$tmp/port" &
srv_pid=$!
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port="$(cat "$tmp/port")"
[ -n "$port" ] || { echo "FAIL: pin server did not report a port"; exit 1; }
pins="$tmp/pins.tsv"

# Right size -> clean.
printf 'io.flatpark.Pin\thttp://127.0.0.1:%s/payload.bin\t10\n' "$port" > "$pins"
assert_ok env FLATPARK_DATA_DIR="$data" LINK_CHECK_EXTRA_DATA="$pins" node "$ROOT/site/tools/check-links.mjs"
assert_ok node "$ROOT/scripts/registry/download-extra-data.mjs" "http://127.0.0.1:$port/payload.bin" "$tmp/payload.bin"
assert_eq "$(cat "$tmp/payload.bin")" "0123456789"

# Re-uploaded (size drifted from the pin) and deleted (404) -> both broken.
printf 'io.flatpark.Pin\thttp://127.0.0.1:%s/payload.bin\t11\nio.flatpark.Pin\thttp://127.0.0.1:%s/gone.bin\t10\n' "$port" "$port" > "$pins"
set +e
out="$(FLATPARK_DATA_DIR="$data" LINK_CHECK_EXTRA_DATA="$pins" LINK_CHECK_RETRIES=0 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 on a drifted and a deleted pin, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); const b=d.results.filter(r=>!r.ok&&r.type==="extra-data"); if(d.broken!==2||b.length!==2){console.error(JSON.stringify(d.results));process.exit(1)}'
kill "$srv_pid" 2>/dev/null; wait "$srv_pid" 2>/dev/null || true

# A host that rate-limits us (429) is up: a warning for an informational link,
# still broken for a screenshot and for a pinned download.
cat > "$tmp/busy-server.mjs" <<'EOF'
import { createServer } from 'node:http';
const srv = createServer((req, res) => { res.writeHead(429); res.end(); });
srv.listen(0, '127.0.0.1', () => console.log(srv.address().port));
EOF
: > "$tmp/port"
node "$tmp/busy-server.mjs" > "$tmp/port" &
srv_pid=$!
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port="$(cat "$tmp/port")"
[ -n "$port" ] || { echo "FAIL: busy server did not report a port"; exit 1; }
busy="$tmp/busy"; mkdir -p "$busy/apps"
cat > "$busy/apps/io.flatpark.Busy.json" <<EOF
{ "id": "io.flatpark.Busy", "name": "Busy", "screenshots": [{ "url": "http://127.0.0.1:$port/shot.png" }], "website": "http://127.0.0.1:$port/", "urls": {}, "sourceUrl": "" }
EOF
printf 'io.flatpark.Busy\thttp://127.0.0.1:%s/payload.bin\t10\n' "$port" > "$pins"
set +e
out="$(FLATPARK_DATA_DIR="$busy" LINK_CHECK_EXTRA_DATA="$pins" LINK_CHECK_RETRIES=0 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 for a rate-limited screenshot and pin, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); const w=d.results.find(r=>r.type==="website"); if(d.broken!==2||d.warned!==1||!w.warn){console.error(JSON.stringify(d.results));process.exit(1)}'
kill "$srv_pid" 2>/dev/null; wait "$srv_pid" 2>/dev/null || true

# A GitLab host that gates its issue tracker (gitlab.gnome.org answers
# automated clients 404 or 406 there): the API decides, and only for a 404 or
# 406 on <project>/-/issues, never for a screenshot. A local server plays the
# host: the page always 404s, the API knows owner/project and not gone/project.
cat > "$tmp/gitlab-server.mjs" <<'EOF2'
import { createServer } from 'node:http';
const srv = createServer((req, res) => {
  if (req.url === '/api/v4/projects/owner%2Fproject/issues?per_page=1') {
    res.writeHead(200, { 'content-type': 'application/json' });
    return res.end('[]');
  }
  if (req.url === '/users/sign_in') { res.writeHead(200); return res.end('sign in'); }
  if (req.url === '/api/v4/projects/busy%2Fproject/issues?per_page=1') { res.writeHead(429); return res.end(); }
  // GitLab sends a project that is gone or private to its sign-in page
  if (req.url.startsWith('/private/')) { res.writeHead(302, { location: '/users/sign_in' }); return res.end(); }
  res.writeHead(req.url.startsWith('/other/') ? 410 : 404);
  res.end();
});
srv.listen(0, '127.0.0.1', () => console.log(srv.address().port));
EOF2
: > "$tmp/port"
node "$tmp/gitlab-server.mjs" > "$tmp/port" &
srv_pid=$!
for _ in $(seq 50); do [ -s "$tmp/port" ] && break; sleep 0.1; done
port="$(cat "$tmp/port")"
[ -n "$port" ] || { echo "FAIL: gitlab server did not report a port"; exit 1; }
gated="$tmp/gated"; mkdir -p "$gated/apps"
cat > "$gated/apps/io.flatpark.Gated.json" <<EOF2
{ "id": "io.flatpark.Gated", "name": "Gated", "screenshots": [], "website": "", "urls": { "bugtracker": "http://127.0.0.1:$port/owner/project/-/issues" }, "sourceUrl": "" }
EOF2
# The API has the project's issues -> OK, not even a warning.
out="$(FLATPARK_DATA_DIR="$gated" LINK_CHECK_RETRIES=0 LINK_CHECK_GITLAB_HOSTS=127.0.0.1 node "$ROOT/site/tools/check-links.mjs" --json)"
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==0||d.warned!==0){console.error(JSON.stringify(d.results));process.exit(1)}'
# Not a GitLab host on the list -> the 404 is a broken link.
set +e
FLATPARK_DATA_DIR="$gated" LINK_CHECK_RETRIES=0 node "$ROOT/site/tools/check-links.mjs" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: a 404 from a host not on the GitLab list should be broken, got $rc"; exit 1; }
# A project the API doesn't know, one sent to the sign-in page, another path,
# another status, and a screenshot of a tracker that is open -> all broken.
cat > "$gated/apps/io.flatpark.Gated.json" <<EOF2
{ "id": "io.flatpark.Gated", "name": "Gated", "screenshots": [{ "url": "http://127.0.0.1:$port/owner/project/-/issues" }], "website": "http://127.0.0.1:$port/owner/project/missing", "urls": { "bugtracker": "http://127.0.0.1:$port/gone/project/-/issues", "help": "http://127.0.0.1:$port/other/project/-/issues", "contact": "http://127.0.0.1:$port/private/project/-/issues" }, "sourceUrl": "" }
EOF2
set +e
out="$(FLATPARK_DATA_DIR="$gated" LINK_CHECK_RETRIES=0 LINK_CHECK_GITLAB_HOSTS=127.0.0.1 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 for an unknown project, a sign-in redirect, another path, another status and a screenshot, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==5||d.warned!==0){console.error(JSON.stringify(d.results));process.exit(1)}'
# Any other link that lands on the sign-in page (a homepage of a project that
# is gone or private) is broken; a 429 from the API is only a warning.
cat > "$gated/apps/io.flatpark.Gated.json" <<EOF2
{ "id": "io.flatpark.Gated", "name": "Gated", "screenshots": [], "website": "http://127.0.0.1:$port/private/project", "urls": { "bugtracker": "http://127.0.0.1:$port/busy/project/-/issues" }, "sourceUrl": "" }
EOF2
set +e
out="$(FLATPARK_DATA_DIR="$gated" LINK_CHECK_RETRIES=0 LINK_CHECK_GITLAB_HOSTS=127.0.0.1 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 for a homepage on the sign-in page, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); const w=d.results.find(r=>r.type==="website"); if(d.broken!==1||d.warned!==1||w.ok){console.error(JSON.stringify(d.results));process.exit(1)}'
kill "$srv_pid" 2>/dev/null; wait "$srv_pid" 2>/dev/null || true

# A screenshot committed in the registry is never fetched (its main URL 404s
# until the PR merges): enrich's finding decides it, present or missing.
local_data="$tmp/local"; mkdir -p "$local_data/apps"
cat > "$local_data/apps/io.flatpark.Shot.json" <<'EOF'
{ "id": "io.flatpark.Shot", "name": "Shot", "website": "", "urls": {}, "sourceUrl": "", "screenshots": [
  { "url": "/screenshots/io.flatpark.Shot-0-abc.webp", "registryFile": "registry/io.flatpark.Shot/editor.png" } ] }
EOF
assert_ok env FLATPARK_DATA_DIR="$local_data" node "$ROOT/site/tools/check-links.mjs"
cat > "$local_data/apps/io.flatpark.Shot.json" <<'EOF'
{ "id": "io.flatpark.Shot", "name": "Shot", "website": "", "urls": {}, "sourceUrl": "", "screenshots": [
  { "url": "https://raw.githubusercontent.com/flatpark/flatpark/main/registry/io.flatpark.Shot/gone.png", "registryFile": "registry/io.flatpark.Shot/gone.png", "missing": true } ] }
EOF
set +e
out="$(FLATPARK_DATA_DIR="$local_data" node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 on a registry screenshot that is missing, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==1||d.results[0].url!=="registry/io.flatpark.Shot/gone.png"){console.error(JSON.stringify(d.results));process.exit(1)}'
# catalog.upstream_issues is an external link like any other: checked.
up_data="$tmp/up-data"
mkdir -p "$up_data/apps"
cat > "$up_data/apps/io.flatpark.Up.json" <<'JSON'
{ "id": "io.flatpark.Up", "name": "Up", "screenshots": [], "website": "", "urls": {}, "sourceUrl": "", "upstreamIssues": "http://127.0.0.1:9/owner/project/issues" }
JSON
set +e
out="$(FLATPARK_DATA_DIR="$up_data" LINK_CHECK_RETRIES=0 node "$ROOT/site/tools/check-links.mjs" --json)"
rc=$?
set -e
[ "$rc" -eq 1 ] || { echo "FAIL: expected exit 1 on a dead upstream_issues link, got $rc"; exit 1; }
printf '%s' "$out" | node -e 'const d=JSON.parse(require("fs").readFileSync(0,"utf8")); if(d.broken!==1||d.results[0].type!=="upstream_issues"){console.error(JSON.stringify(d.results));process.exit(1)}'
echo "test_check_links: PASS"
