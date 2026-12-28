#!/usr/bin/env bash
# Header type-ahead ranking and modal filters, on a fixture catalog.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

out="$(node --input-type=module -e "
import { buildIndex, runQuery } from '$ROOT/site/src/scripts/search.js';

const apps = [
  { id: 'com.anthropic.claude', name: 'Claude', summary: 'Anthropic desktop client', section: 'ai', tags: ['AI', 'Chat'] },
  { id: 'dev.ccswitch.CCSwitch', name: 'CC Switch', summary: 'Switch between Claude Code accounts', section: 'ai', tags: ['AI'] },
  { id: 'io.example.Ollama', name: 'Ollama', summary: 'Run local models', section: 'ai', tags: ['AI', 'LLM'] },
  { id: 'io.example.Ledger', name: 'Ledger', summary: 'Plain-text accounting', section: 'finance', tags: ['Money'] },
  { id: 'io.example.Vscodium', name: 'VSCodium', summary: 'Code editor', section: 'development', tags: ['Editor'] },
];
const sections = { ai: 'AI', finance: 'Finance', development: 'Development' };
const index = buildIndex(apps, sections);
const names = (q) => runQuery(index, q).apps.map((h) => h.app.name).join(',');
const cats = (q) => runQuery(index, q).categories.map((c) => c.slug + ':' + c.n).join(',');

const lines = [
  // A category name pulls up its whole section, plus the category itself.
  'ai.apps=' + names('ai'),
  'ai.cats=' + cats('ai'),
  // A second token narrows rather than widens (tokens are ANDed).
  'ai-claude=' + names('ai claude'),
  // Exact name wins over a summary mention of the same word.
  'claude=' + names('claude'),
  // Fuzzy: dropped letters still find the app.
  'vscd=' + names('vscd'),
  // The summary counts, not just the name…
  'accounting=' + names('accounting'),
  // …fuzzily too, but only within a word, never across the whole sentence.
  'modls=' + names('modls'),
  'rlm=' + names('rlm'),
  // Nothing matches -> nothing shown.
  'zzz=' + names('zzz') + '|' + cats('zzz'),
  // Category label in the reader's language matches too.
  'finance=' + names('finance'),
];

// A translated name is shown on its locale's pages; every name still matches.
const wecom = { id: 'com.example.WeCom', name: 'WeCom', names: { 'zh-Hans': '企业微信' }, summary: 'Work chat', section: 'social', tags: [] };
const zhIndex = buildIndex([...apps, wecom], sections, [], 'zh-Hans');
const enIndex = buildIndex([...apps, wecom], sections, [], 'en');
const shown = (idx, q) => runQuery(idx, q).apps.map((h) => h.app.name).join(',');
lines.push('zh.wecom=' + shown(zhIndex, 'wecom'), 'zh.qiye=' + shown(zhIndex, '企业'), 'en.qiye=' + shown(enIndex, '企业'));
console.log(lines.join('\n'));
")"

get() { printf '%s\n' "$out" | grep "^$1=" | cut -d= -f2-; }

assert_eq "$(get ai.apps)" "CC Switch,Claude,Ollama"
assert_eq "$(get ai.cats)" "ai:3"
assert_eq "$(get ai-claude)" "Claude,CC Switch"
assert_eq "$(get claude)" "Claude,CC Switch"
assert_eq "$(get vscd)" "VSCodium"
assert_eq "$(get accounting)" "Ledger"
assert_eq "$(get modls)" "Ollama"
assert_eq "$(get rlm)" ""
assert_eq "$(get zzz)" "|"
assert_eq "$(get finance)" "Ledger"
assert_eq "$(get zh.wecom)" "企业微信"
assert_eq "$(get zh.qiye)" "企业微信"
assert_eq "$(get en.qiye)" "WeCom"

use_tmp
mkdir "$tmp/apps"
FLATPARK_DATA_DIR="$tmp" node --input-type=module - "$ROOT" <<'JS'
import assert from 'node:assert/strict';
import { writeFileSync } from 'node:fs';

const root = process.argv[2];
const { buildIndex, runQuery, filterAppHits, clearSearchFilters } = await import(root + '/site/src/scripts/search.js');
const { GET } = await import(root + '/site/src/pages/search-index.json.ts');
const fixtures = [
  { name: 'Editor', section: 'ai', sections: ['ai', 'development', 'development'], arches: ['aarch64', 'x86_64'], license: { label: 'MIT OR Apache-2.0' } },
  { name: 'Beta', section: 'development', arches: ['x86_64'], proprietary: true },
  { name: 'Gamma', section: 'office', arches: ['aarch64'], license: { label: 'MIT AND Proprietary' } },
  { name: 'Delta', section: 'ai', arches: ['x86_64'], license: { label: 'NOASSERTION' } },
  { name: 'Epsilon', section: 'development', proprietary: false, license: null },
  { name: 'Zeta', section: 'office', license: { label: 'MIT AND LicenseRef-Custom' } },
  { name: 'Available', section: 'office', summary: 'Available editor', proprietary: true, license: { label: 'Proprietary' }, sourcePublic: true },
  { name: 'Eta', section: 'office', summary: 'Spreadsheet', arches: ['aarch64'], license: { label: 'MIT' } },
  { name: 'AyuGram', section: 'communication', summary: 'Messenger', license: { label: 'GPL-3.0-with-OpenSSL-exception' } },
  { name: 'PyMOL GTK', section: 'science', summary: 'Molecular visualization', license: { label: 'LicenseRef-PyMOL-Open-Source AND BSD-3-Clause' }, sourcePublic: true },
];
for (const app of fixtures) {
  writeFileSync(process.env.FLATPARK_DATA_DIR + '/apps/' + app.name + '.json', JSON.stringify({
    id: 'io.example.' + app.name, summary: 'Text editor', ...app,
  }));
}
const docs = [{ slug: 'setup', title: 'Installation', headings: ['Install FlatPark'] }];
const index = buildIndex(await GET().json(), {}, docs);
assert.equal(index.apps.find((app) => app.name === 'AyuGram').license, 'open-source');
// A custom licence is not assumed to be open source, even when its name says so.
assert.equal(index.apps.find((app) => app.name === 'PyMOL GTK').license, 'source-available');
const hits = runQuery(index, 'editor').apps;
const selections = (choices) =>
  Object.fromEntries(Object.entries(choices).map(([group, values]) => [group, new Set(values)]));
const filter = (choices = {}, source = hits) => filterAppHits(source, selections(choices));
const names = (result) => result.apps.map(({ app }) => app.name);
const count = (result, group, value) => result.counts[group].get(value) || 0;

const unfiltered = filter();
assert.deepEqual(names(unfiltered), ['Editor', 'Available', 'Beta', 'Delta', 'Epsilon', 'Gamma', 'Zeta']);
assert.equal(count(unfiltered, 'categories', 'development'), 3);
assert.equal(count(unfiltered, 'arches', 'aarch64'), 2);
assert.equal(count(unfiltered, 'arches', 'x86_64'), 3);
assert.equal(count(unfiltered, 'license', 'open-source'), 1);
assert.equal(count(unfiltered, 'license', 'source-available'), 1);
for (const name of ['Delta', 'Epsilon', 'Zeta']) {
  assert.equal(index.apps.find((app) => app.name === name).license, undefined);
}
assert.equal(count(unfiltered, 'license', 'proprietary'), 2);

assert.deepEqual(names(filter({ categories: ['development', 'office'] })), ['Editor', 'Available', 'Beta', 'Epsilon', 'Gamma', 'Zeta']);
assert.deepEqual(names(filter({ license: ['open-source', 'proprietary'] })), ['Editor', 'Beta', 'Gamma']);
assert.deepEqual(names(filter({ license: ['source-available'] })), ['Available']);
assert.deepEqual(names(filter({ license: ['open-source', 'source-available'] })), ['Editor', 'Available']);
assert.deepEqual(names(filter({ arches: ['aarch64', 'x86_64'] })), ['Editor', 'Beta', 'Delta', 'Gamma']);

const selected = { categories: ['development'], license: ['open-source', 'proprietary'], arches: ['aarch64'] };
const combined = filter(selected);
assert.deepEqual(names(combined), ['Editor']);
assert.equal(count(combined, 'categories', 'office'), 1);
assert.equal(count(combined, 'license', 'proprietary'), 0);
assert.equal(count(combined, 'license', 'source-available'), 0);
assert.equal(count(combined, 'arches', 'x86_64'), 2);
assert.deepEqual(names(filter({ ...selected, license: ['proprietary'] })), []);
const active = selections(selected);
const options = Object.values(selected).flat().map(() => ({ checkbox: { checked: true } }));
clearSearchFilters(active, options);
assert.deepEqual(filterAppHits(hits, active), unfiltered);
assert.ok(options.every(({ checkbox }) => !checkbox.checked));
assert.deepEqual(names(filter({ arches: ['aarch64'] }, index.apps.map((app) => ({ app })))), ['Editor', 'Eta', 'Gamma']);
assert.deepEqual(runQuery(index, 'installation').apps, []);
assert.equal(runQuery(index, 'installation').docs[0].doc.slug, 'setup');
JS

echo "test_site_search: ok"
