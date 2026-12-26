#!/usr/bin/env bash
# Every locale in site/src/i18n/config.mjs has to be wired into the few places
# that cannot read the table at runtime: its dictionary, its own 404 page
# (Pages looks the file up by path), and the docs routes the Functions run on.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/setup.sh"
skip_unless node

node --input-type=module -e "
import fs from 'node:fs';
import assert from 'node:assert/strict';
import { locales, prefixedLocales } from '$ROOT/site/src/i18n/config.mjs';

const site = '$ROOT/site';
const en = JSON.parse(fs.readFileSync(site + '/src/i18n/locales/en.json', 'utf8'));
for (const l of locales) {
  const file = site + '/src/i18n/locales/' + l + '.json';
  assert.ok(fs.existsSync(file), 'missing dictionary ' + file);
  const dict = JSON.parse(fs.readFileSync(file, 'utf8'));
  assert.deepEqual(Object.keys(dict).sort(), Object.keys(en).sort(), l + '.json keys differ from en.json');
}
const routes = JSON.parse(fs.readFileSync(site + '/public/_routes.json', 'utf8')).include;
for (const l of prefixedLocales) {
  assert.ok(fs.existsSync(site + '/src/pages/' + l + '/404.astro'), 'missing src/pages/' + l + '/404.astro');
  for (const r of ['/' + l + '/docs', '/' + l + '/docs/*', '/' + l + '/docs.md'])
    assert.ok(routes.includes(r), '_routes.json lacks ' + r);
}
"

echo "test_i18n_locales: ok"
