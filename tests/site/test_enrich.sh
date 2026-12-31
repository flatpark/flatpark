#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node
[ -d "$ROOT/site/node_modules/yaml" ] && [ -d "$ROOT/site/node_modules/fast-xml-parser" ] \
    || { echo "test_enrich: SKIP (site deps not installed)"; exit 0; }

use_tmp
registry="$tmp/registry"
app="$registry/io.flatpark.TestOne"
mkdir -p "$app"

cat > "$app/io.flatpark.TestOne.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="red"/></svg>
EOF
# A link to an image outside the app directory must stay uncached.
ln -s "$tmp/independent.svg" "$app/linked.png"
cp "$app/io.flatpark.TestOne.svg" "$tmp/independent.svg"
cat > "$app/io.flatpark.TestOne.yml" <<'EOF'
id: io.flatpark.TestOne
runtime: org.freedesktop.Platform
runtime-version: "26.08"
sdk: org.freedesktop.Sdk
command: test-one
finish-args:
  - --share=network
  - --socket=wayland
  - --device=dri
  - --device=all
  - --talk-name=org.freedesktop.secrets
EOF
cat > "$app/io.flatpark.TestOne.metainfo.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.flatpark.TestOne</id>
  <name>Test One</name>
  <name xml:lang="zh-CN">测试一号</name>
  <summary>First test app</summary>
  <project_license>MIT</project_license>
  <developer id="io.flatpark"><name>FlatPark Test Dev</name><name xml:lang="zh-Hans">FlatPark 测试开发者</name></developer>
  <url type="homepage">https://example.org/</url>
  <keywords><keyword>Vault</keyword><keyword xml:lang="ja">金庫</keyword><keyword xml:lang="zh-CN">保险箱</keyword></keywords>
  <description>
    <p>A test application for FlatPark.</p>
    <p>Run <code>test-one --help</code> for usage. Report issues on the <a href="https://github.com/flatpark/flatpark/issues">FlatPark tracker</a> or see https://flatpark.org/docs/users/setup/.</p>
    <p>See https://example.org/docs。 Also https://example.org/O'Reilly and 'https://example.org/guide' and https://example.org/wiki/日本語（注）.</p>
    <p>Features:</p>
    <ul>
      <li>Feature alpha</li>
      <li xml:lang="zh-Hans">特性 alpha 列表项</li>
      <li>Optional cap: <code>flatpak override --user --filesystem=home io.flatpark.TestOne</code></li>
    </ul>
    <ol>
      <li>Step one</li>
      <li>Step two</li>
    </ol>
  </description>
  <description xml:lang="zh-Hans">
    <p>一个用于 FlatPark 的测试应用。</p>
    <ul><li>特性 alpha</li></ul>
  </description>
  <screenshots><screenshot type="default"><caption>Main</caption><caption xml:lang="zh-Hans">主界面</caption><image>https://example.org/shot.png</image></screenshot><screenshot><caption>Own</caption><image>https://raw.githubusercontent.com/flatpark/flatpark/main/registry/io.flatpark.TestOne/own.png</image></screenshot><screenshot><caption>Gone</caption><image>https://raw.githubusercontent.com/flatpark/flatpark/main/registry/io.flatpark.TestOne/gone.png</image></screenshot><screenshot><image>https://raw.githubusercontent.com/flatpark/flatpark/main/registry/io.flatpark.TestOne/linked.png</image></screenshot><screenshot><image>http://127.0.0.1/fixture.png</image></screenshot></screenshots>
  <releases>
    <release version="1.0" date="2026-01-01">
      <description><p>First release.</p><ul><li>Fixed beta</li><li xml:lang="zh-Hans">修复 beta</li></ul></description>
      <description xml:lang="zh-Hans"><p>首个版本。</p></description>
    </release>
  </releases>
</component>
EOF
# A single flatpark.yml carries both the registry fields (id/name/summary/build)
# and developer metadata (website/maintainer) that enrich.mjs reads.
cat > "$app/flatpark.yml" <<'EOF'
id: io.flatpark.TestOne
name: Test One
summary: First test app
build:
  manifest: io.flatpark.TestOne.yml
catalog:
  category: Utility
  subcategories: [files, passwords]
  interface: cli
  upstream_issues: https://example.org/issues
  host_setup:
    - en: Set up the host service.
      zh-Hans: 设置宿主机服务。
  web_ui:
    url: http://127.0.0.1:8080/ui
    launch:
      en: Start the app before opening the URL.
  optional_overrides:
    - id: read-downloads
      args: ["--filesystem=xdg-download:ro"]
      detail: {en: Read files in Downloads.}
    - id: home-and-devices
      args: ["--filesystem=home", "--device=all"]
      detail: {en: Use home files and additional devices.}
  known_limitations:
    - en: Launch at login is unavailable.
  known_bugs: [10, 11, 12, 13, 14, 15, 16]
  upstream_stance: {stance: unsupported, url: "https://example.org/discussion/1"}
  flathub_overlap: {dedupe_recommend: hide-flathub, reason: {en: Flathub's has fallen behind., zh-Hans: Flathub 版落后了。}}
  tested:
    version: "1.0"
    date: 2026-12-30
    results:
      - {feature: {en: Start-up}, result: works}
      - {feature: {en: Tray icon}, result: broken, note: {en: Never appears.}}
website: https://example.org/
maintainer:
  github: testuser
  email: test@example.org
policy:
  dangerous_permissions:
    - permission: --device=all
      reason: >-
        Talks to USB security keys
        directly over hidraw.
    - --talk-name=org.freedesktop.secrets
packaging:
  - kind: seeded-config
    detail:
      en: Turns off the in-app updater on first launch.
      zh-Hans: 首次启动时关闭应用内更新器。
requires:
  - remote: flathub
    ref: org.winehq.Wine//stable-26.08
    name: Wine
EOF

# catalog.interface: cli marks the app as a command-line tool (its launcher opens
# in a terminal; the descriptor audit holds the two together). Its Keywords=
# feed search: [Desktop Entry] only, untranslated plus site locales.
cat > "$app/io.flatpark.TestOne.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Test One
Exec=test-one
Terminal=true
Keywords=password;vault;secrets;
Keywords[de]=Passwort;
Keywords[ru]=пароль;

[Desktop Action new]
Keywords=ignored;
EOF

# The listing date ("Recently added" sort) is read out of git, so the fixture
# registry has to be a real repo for that field to be exercised at all.
# A screenshot committed next to the metainfo (a 1x1 PNG): enrich reads it
# from the checkout, since its main URL 404s until the PR merges.
printf '%s' iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg== \
    | base64 -d > "$app/own.png"
git -C "$registry" init -q
git -C "$registry" add -A
git -C "$registry" -c user.name=test -c user.email=test@example.org -c commit.gpgsign=false \
    commit -qm "add test app"

data="$tmp/data"
REGISTRY_DIR="$registry" DATA_DIR="$data" "$ROOT/scripts/catalog/gen-apps-json.sh"
cat > "$tmp/issues.mjs" <<'EOF'
const fetchOriginal = globalThis.fetch;
globalThis.fetch = async (url, opts) => {
  const match = /^https:\/\/api\.github\.com\/repos\/flatpark\/flatpark\/issues\/(\d+)$/.exec(url);
  if (!match) return fetchOriginal(url, opts);
  const number = Number(match[1]);
  if (number === 12) return new Response(null, { status: 503 });
  if (number === 13) return Response.json({ number, title: 'Pull request', state: 'open', pull_request: {} });
  if (number === 14) return new Response(null, { status: 404 });
  if (number === 15) return new Response(null, { status: 410 });
  if (number === 16) return Response.json({ number: 17, title: 'Other issue', state: 'open' });
  return Response.json({ number, title: `Test issue ${number}`, state: number === 10 ? 'open' : 'closed' });
};
EOF
FLATPARK_DATA_DIR="$data" node --import "$tmp/issues.mjs" --input-type=module - "$ROOT/site/tools/enrich.mjs" <<'EOF'
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
const { packagingOf } = await import(pathToFileURL(process.argv[2]));

const host = { kind: 'host-command', detail: { en: 'Runs a host tool.', 'zh-Hans': '运行主机工具。' } };
const sandbox = { kind: 'sandbox-off', detail: { en: 'Turns off the internal sandbox.' } };
const modified = { kind: 'injected-code', detail: { en: 'Loads a shim.' } };

for (const [declared, support, level] of [
  [[], [], 'unmodified'],
  [[], ['helper'], 'adapted'],
  [[modified], ['helper'], 'modified'],
]) {
  const normal = packagingOf(declared, support);
  assert.equal(normal.level, level);
  assert.equal(normal.reducedIsolation, false);

  for (const disclosures of [[host], [sandbox], [host, sandbox]]) {
    const reduced = packagingOf([...declared, ...disclosures], support);
    assert.equal(reduced.level, level);
    assert.equal(reduced.reducedIsolation, true);
    assert.deepEqual(reduced.items, [
      ...disclosures.map((item) => ({ ...item, level: null })),
      ...normal.items,
    ]);
  }
}
EOF

out="$data/apps/io.flatpark.TestOne.json"
assert_file "$out"
node - "$out" "$data/catalog.json" <<'EOF'
const assert = require('node:assert/strict');
const fs = require('node:fs');
const read = (file) => JSON.parse(fs.readFileSync(file, 'utf8'));
const app = read(process.argv[2]);
const details = app.catalogDetails;
assert.equal(app.webUi, false);
assert.equal(app.upstreamIssues, 'https://example.org/issues');
assert.equal(details.host_setup[0]['zh-Hans'], '设置宿主机服务。');
assert.equal(details.web_ui.url, 'http://127.0.0.1:8080/ui');
assert.equal(details.web_ui.launch.en, 'Start the app before opening the URL.');
assert.equal(details.known_limitations[0].en, 'Launch at login is unavailable.');
assert.deepEqual(details.upstream_stance, { stance: 'unsupported', url: 'https://example.org/discussion/1' });
assert.equal(details.tested.date, '2026-12-30');
assert.deepEqual(details.tested.results.map(({ result }) => result), ['works', 'broken']);
assert.deepEqual(details.known_bugs.map(({ title, state }) => [title, state]), [
  ['Test issue 10', 'open'], ['Test issue 11', 'closed'], [undefined, undefined],
]);
assert.equal(details.known_bugs[2].url, 'https://github.com/flatpark/flatpark/issues/12');
assert.deepEqual(details.flathub_overlap, {
  dedupe_recommend: 'hide-flathub',
  reason: { en: "Flathub's has fallen behind.", 'zh-Hans': 'Flathub 版落后了。' },
});
const overlapFile = require('node:path').join(require('node:path').dirname(process.argv[3]), 'flathub-overlap.json');
assert.deepEqual(read(overlapFile), [{
  id: 'io.flatpark.TestOne',
  flathub_id: 'io.flatpark.TestOne',
  reason: "Flathub's has fallen behind.",
  dedupe_recommend: 'hide-flathub',
}]);
const exported = read(process.argv[3]).apps[0].optional_overrides;
assert.deepEqual(exported, details.optional_overrides);
assert.deepEqual(exported[1].permissions.map(({ key, level, writable }) => [key, level, writable]), [
  ['filesystem.home', 'caution', true], ['device.all', 'warning', undefined],
]);
EOF
# permissions mapped from finish-args
assert_contains "$out" "\"label\": \"Network access\""
assert_contains "$out" "\"label\": \"Wayland display\""
assert_contains "$out" "\"label\": \"GPU acceleration\""
# a declared reason rides on its permission; a bare-string declaration has none
node -e '
const a = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const by = (k) => a.permissions.find((p) => p.key === k);
if (by("device.all").reason !== "Talks to USB security keys directly over hidraw.") throw new Error("reason " + by("device.all").reason);
if ("reason" in by("talk_name.secrets") || "reason" in by("device.dri")) throw new Error("unexpected reason");
' "$out"
# metainfo-derived fields
assert_contains "$out" "\"FlatPark Test Dev\""
# Translated <name>s are kept per site locale (zh-CN counts as zh-Hans); the developer's is not.
node -e '
const a = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
if (JSON.stringify(a.names) !== JSON.stringify({ "zh-Hans": "测试一号" })) throw new Error("names " + JSON.stringify(a.names));
' "$out"
# Search keywords: metainfo then .desktop, deduplicated, other languages dropped.
node -e '
const a = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const want = ["Vault", "保险箱", "password", "secrets", "Passwort"];
if (JSON.stringify(a.keywords) !== JSON.stringify(want)) throw new Error("keywords " + JSON.stringify(a.keywords));
' "$out"
assert_contains "$out" "A test application for FlatPark."
# description is parsed into ordered blocks: paragraphs + list items
assert_contains "$out" "\"type\": \"list\""
assert_contains "$out" "Feature alpha"
# inline <code> and <a href="..."> inside <p> and <li> are kept as distinct runs,
# bare http(s) URLs become links without trailing punctuation, and <ol> keeps ordered: true
assert_contains "$out" "\"code\": \"test-one --help\""
assert_contains "$out" "\"text\": \"Run \""
assert_contains "$out" "\"text\": \" for usage. Report issues on the \""
assert_contains "$out" "\"href\": \"https://github.com/flatpark/flatpark/issues\""
assert_contains "$out" "\"text\": \"FlatPark tracker\""
assert_contains "$out" "\"href\": \"https://flatpark.org/docs/users/setup/\""
assert_contains "$out" "\"ordered\": true"
# CJK punctuation stops the URL, Unicode paths & internal apostrophes survive,
# and surrounding single quotes stay outside the link.
node -e '
const a = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const p = a.description.find((b) => b.type === "p" && (b.runs || []).some((r) => r.href === "https://example.org/docs"));
if (!p) throw new Error("missing CJK/apostrophe linkify paragraph");
const expected = [
  { text: "See " },
  { text: "https://example.org/docs", href: "https://example.org/docs" },
  { text: "。 Also " },
  { text: "https://example.org/O\x27Reilly", href: "https://example.org/O\x27Reilly" },
  { text: " and \x27" },
  { text: "https://example.org/guide", href: "https://example.org/guide" },
  { text: "\x27 and " },
  { text: "https://example.org/wiki/日本語", href: "https://example.org/wiki/日本語" },
  { text: "（注）." },
];
if (JSON.stringify(p.runs) !== JSON.stringify(expected)) {
  throw new Error("unexpected runs:\n" + JSON.stringify(p.runs, null, 2));
}
' "$out"
assert_contains "$out" "\"code\": \"flatpak override --user --filesystem=home io.flatpark.TestOne\""
assert_contains "$out" "\"text\": \"Optional cap: \""
assert_contains "$out" "\"version\": \"1.0\""
assert_contains "$out" "\"label\": \"MIT\""
assert_contains "$out" "https://example.org/shot.png"
if grep -q '127.0.0.1/fixture.png' "$out"; then
    echo "FAIL: a screenshot blocked by the destination policy was published"
    exit 1
fi
assert_contains "$out" "\"registryFile\": \"registry/io.flatpark.TestOne/own.png\""
assert_contains "$out" "\"url\": \"/screenshots/io.flatpark.TestOne-1-"
ls "$data"/screenshots/io.flatpark.TestOne-1-*.webp >/dev/null || { echo "FAIL: registry screenshot not cached"; exit 1; }
# Icon thumbnail: a 128px webp next to the untouched original icon.
assert_contains "$out" "\"icon\": \"/icons/io.flatpark.TestOne.svg\""
assert_contains "$out" "\"iconThumb\": \"/icons/io.flatpark.TestOne-128-"
first_thumb="$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).iconThumb)' "$out")"
assert_file "$data$first_thumb"
assert_file "$data/icons/io.flatpark.TestOne.svg"
assert_contains "$out" "\"registryFile\": \"registry/io.flatpark.TestOne/gone.png\""
assert_contains "$out" "\"missing\": true"
assert_ok node -e '
  const shot = JSON.parse(require("fs").readFileSync(process.argv[1])).screenshots
    .find((s) => s.registryFile?.endsWith("/linked.png"));
  if (!shot?.missing || shot.url.startsWith("/screenshots/")) process.exit(1);
' "$out"
# Permissions and sections are emitted as stable keys next to their English
# text: the site translates the key and falls back to the text, so both have
# to survive. A label without its key would silently pin the panel to English.
assert_contains "$out" "\"key\": \"share.network\""
assert_contains "$out" "\"key\": \"socket.wayland\""
assert_contains "$out" "\"key\": \"device.dri\""
assert_contains "$out" "\"section\": \"utilities\""
# A subcategory of another section lists the app there too, after its own.
assert_ok node -e "
  const a = JSON.parse(require('fs').readFileSync('$out', 'utf8'));
  if (a.sections.join(',') !== 'utilities,security') throw new Error('sections: ' + a.sections);
  if (a.subcategories.join(',') !== 'files,passwords') throw new Error('subcategories: ' + a.subcategories);
"
assert_contains "$out" "\"cli\": true"
assert_contains "$out" "\"webUi\": false"
# listing date: the commit that first added the app dir, independent of the
# release date that drives "updated" (2026-01-01 here)
assert_ok node -e "
  const a = JSON.parse(require('fs').readFileSync('$out','utf8')).added;
  if (!/^\d{4}-\d{2}-\d{2}T/.test(a || '')) throw new Error('bad added: ' + a);
"
# AppStream ships translations inline as xml:lang siblings. FlatPark renders
# app content in the source language, so every one of them must be absent: a
# leaked translated <p> concatenates onto the English prose, and a translated
# <name> or <caption> makes the field an array, which renders as empty.
assert_contains "$out" "\"caption\": \"Main\""
assert_contains "$out" "First release."
assert_contains "$out" "Fixed beta"
if grep -q "测试开发者\|一个用于\|特性 alpha\|主界面\|首个版本\|列表项\|修复 beta" "$out"; then
    echo "FAIL: xml:lang translation leaked into source-language content"
    exit 1
fi
# requires: installed alongside by the install command
assert_contains "$out" "\"installCmd\": \"flatpak install flatpark io.flatpark.TestOne && flatpak install flathub org.winehq.Wine//stable-26.08\""
assert_contains "$out" "\"name\": \"Wine\""

# flatpark.yml-derived maintainer
assert_contains "$out" "\"github\": \"testuser\""
# catalog.interface: web — a terminal launcher that serves a browser page is marked Web UI,
# not cli — the .desktop alone can't tell a local server from a CLI tool.
# Also replace the icon bytes to verify the new hash replaces and prunes the old thumb.
sed -i 's/^  interface: cli$/  interface: web/' "$app/flatpark.yml"
cat > "$app/io.flatpark.TestOne.svg" <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><rect width="64" height="64" fill="blue"/></svg>
EOF
REGISTRY_DIR="$registry" DATA_DIR="$data" "$ROOT/scripts/catalog/gen-apps-json.sh" >/dev/null
FLATPARK_DATA_DIR="$data" node --import "$tmp/issues.mjs" "$ROOT/site/tools/enrich.mjs" >/dev/null 2>&1
assert_contains "$out" "\"webUi\": true"
assert_contains "$out" "\"cli\": false"
second_thumb="$(node -e 'process.stdout.write(JSON.parse(require("fs").readFileSync(process.argv[1],"utf8")).iconThumb)' "$out")"
[ "$second_thumb" != "$first_thumb" ] || { echo "FAIL: iconThumb hash did not update on icon change"; exit 1; }
assert_file "$data$second_thumb"
[ ! -e "$data$first_thumb" ] || { echo "FAIL: stale iconThumb was not pruned: $first_thumb"; exit 1; }
assert_file "$data/icons/io.flatpark.TestOne.svg"
# enrichment must strip the private source-path fields
if grep -q "_manifest\|_srcDir" "$out"; then echo "FAIL: enriched file still has _ fields"; exit 1; fi
assert_ok node -e "JSON.parse(require('fs').readFileSync('$out','utf8'))"
# packaging transparency: declared seeded-config -> level adapted, detail kept per locale
assert_ok node -e "
const a = JSON.parse(require('fs').readFileSync('$out','utf8'));
if (a.packaging.level !== 'adapted') throw new Error('level ' + a.packaging.level);
const i = a.packaging.items[0];
if (i.kind !== 'seeded-config' || i.detail['zh-Hans'] !== '首次启动时关闭应用内更新器。') throw new Error(JSON.stringify(i));
"
echo "test_enrich: PASS"
