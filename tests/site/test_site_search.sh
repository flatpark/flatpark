#!/usr/bin/env bash
# Header type-ahead ranking, modal filters and sorting on a fixture catalog.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

out="$(node --input-type=module -e "
import { buildIndex, runQuery, matchedKeywords } from '$ROOT/site/src/scripts/search.js';

const apps = [
  { id: 'com.anthropic.claude', name: 'Claude', summary: 'Anthropic desktop client', section: 'ai', tags: ['AI', 'Chat'] },
  { id: 'dev.ccswitch.CCSwitch', name: 'CC Switch', summary: 'Switch between Claude Code accounts', section: 'ai', tags: ['AI'] },
  { id: 'io.example.Ollama', name: 'Ollama', summary: 'Run local models', section: 'ai', tags: ['AI', 'LLM'] },
  { id: 'io.example.Ledger', name: 'Ledger', summary: 'Plain-text accounting', section: 'finance', tags: ['Money'] },
  { id: 'io.example.Vscodium', name: 'VSCodium', summary: 'Code editor', section: 'development', tags: ['Editor'], keywords: ['IDE', 'typescript'] },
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
  // Upstream's .desktop / metainfo keywords match, exactly, by prefix, fuzzily.
  'ide=' + names('ide'),
  'types=' + names('types'),
  'typscript=' + names('typscript'),
  // A keyword is shown only when the row would not otherwise say why it hit.
  'kw.types=' + matchedKeywords(runQuery(index, 'types').apps[0].app, ['types']).join(','),
  'kw.code=' + matchedKeywords(runQuery(index, 'code').apps.find((h) => h.app.name === 'VSCodium').app, ['code']).join(','),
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
assert_eq "$(get ide)" "VSCodium"
assert_eq "$(get types)" "VSCodium"
assert_eq "$(get typscript)" "VSCodium"
assert_eq "$(get kw.types)" "typescript"
assert_eq "$(get kw.code)" ""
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
  { name: 'Editor', section: 'ai', sections: ['ai', 'development', 'development'], arches: ['aarch64', 'x86_64'], license: { label: 'MIT OR Apache-2.0' }, upstreamStars: { count: 5 }, stats: { installs30: 0 } },
  { name: 'Beta', section: 'development', summary: 'Text editor for Gamma and Zeta', arches: ['x86_64'], proprietary: true, upstreamStars: { count: 20 }, stats: { installs30: 7 } },
  { name: 'Gamma', section: 'office', arches: ['aarch64'], license: { label: 'MIT AND Proprietary' }, upstreamStars: { count: 20 }, stats: { installs30: 42 } },
  { name: 'Delta', section: 'ai', arches: ['x86_64'], license: { label: 'NOASSERTION' } },
  { name: 'Epsilon', section: 'development', proprietary: false, license: null, upstreamStars: { count: 0 } },
  { name: 'Zeta', section: 'office', license: { label: 'MIT AND LicenseRef-Custom' }, stats: { installs30: 7 } },
  { name: 'Available', section: 'office', summary: 'Available editor', proprietary: true, license: { label: 'Proprietary' }, sourcePublic: true },
  { name: 'Eta', section: 'office', summary: 'Spreadsheet', arches: ['aarch64'], license: { label: 'MIT' }, upstreamStars: { count: 100 }, stats: { installs30: 100 } },
  { name: 'AyuGram', section: 'communication', summary: 'Messenger', license: { label: 'GPL-3.0-with-OpenSSL-exception' } },
  { name: 'PyMOL GTK', section: 'science', summary: 'Molecular visualization', license: { label: 'LicenseRef-PyMOL-Open-Source AND BSD-3-Clause' }, sourcePublic: true },
];
for (const app of fixtures) {
  writeFileSync(process.env.FLATPARK_DATA_DIR + '/apps/' + app.name + '.json', JSON.stringify({
    id: 'io.example.' + app.name, summary: 'Text editor', ...app,
  }));
}
const docs = [{ slug: 'setup', title: 'Installation', headings: ['Install FlatPark'] }];
const catalog = await GET().json();
const index = buildIndex(catalog, {}, docs);
assert.deepEqual(index.sorts, { relevance: true, stars: true, installs: true });
const sortOptionsFor = (name) => buildIndex(catalog.filter((app) => app.name === name)).sorts;
assert.deepEqual(sortOptionsFor('Delta'), { relevance: true, stars: false, installs: false });
assert.deepEqual(sortOptionsFor('Epsilon'), { relevance: true, stars: true, installs: false });
assert.deepEqual(sortOptionsFor('Zeta'), { relevance: true, stars: false, installs: true });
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
// Stats sort the query's hits, with zero above missing and names breaking ties.
const byStars = filterAppHits(hits, {}, 'stars');
assert.deepEqual(names(byStars), ['Beta', 'Gamma', 'Editor', 'Epsilon', 'Available', 'Delta', 'Zeta']);
assert.deepEqual(names(filterAppHits(hits, {}, 'installs')), ['Gamma', 'Beta', 'Zeta', 'Editor', 'Available', 'Delta', 'Epsilon']);
assert.deepEqual(filterAppHits(hits, {}, 'relevance'), unfiltered);
assert.deepEqual(byStars.counts, unfiltered.counts);
// For these queries the later name has higher relevance, but the metric ties.
for (const [query, sort, expected] of [
  ['gamma', 'stars', ['Beta', 'Gamma']],
  ['zeta', 'installs', ['Beta', 'Zeta']],
]) {
  const tied = runQuery(index, query);
  assert.deepEqual(names(tied), expected.toReversed());
  assert.deepEqual(names(filterAppHits(tied.apps, {}, sort)), expected);
}
const office = selections({ categories: ['office'] });
assert.deepEqual(names(filterAppHits(hits, office, 'installs')), ['Gamma', 'Zeta', 'Available']);
const allApps = index.apps.map((app) => ({ app }));
assert.deepEqual(names(filterAppHits(allApps, office, 'installs')), ['Eta', 'Gamma', 'Zeta', 'Available']);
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
assert.deepEqual(names(filter({ arches: ['aarch64'] }, allApps)), ['Editor', 'Eta', 'Gamma']);
assert.deepEqual(runQuery(index, 'installation').apps, []);
assert.equal(runQuery(index, 'installation').docs[0].doc.slug, 'setup');
JS

echo "test_site_search: ok"
