#!/usr/bin/env node
// Read config/end-of-life.yml and print one tab-separated line per entry:
//
//   <id> TAB <date> TAB <retain> TAB <rebase> TAB <reason>
//
// retain is `none` or `-`, rebase is an id or `-`: never an empty field,
// because bash's `read` with IFS=$'\t' merges consecutive tabs. Exits 1 with every
// problem on stderr when the file is invalid, so a bad entry fails the PR that
// adds it (scripts/registry/check-end-of-life.sh) instead of a publish.
//
// Like read-descriptor.mjs this is not a general YAML parser: the file has one
// shape (a list of flat maps of one-line scalars), and staying dependency-free
// keeps the publish and cleanup jobs free of an npm install.
//
//   read-eol.mjs [file]      default: config/end-of-life.yml next to this script
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const file = process.argv[2] || join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'config', 'end-of-life.yml');
const KEYS = new Set(['id', 'date', 'reason', 'rebase', 'retain']);
// flatpak_is_valid_name: at least three dot-separated elements, each starting
// with a letter or underscore (a dash only allowed in the last), 255 at most.
const ID = /^(?=.{1,255}$)[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+\.[A-Za-z_][A-Za-z0-9_-]*$/;

function unquote(v) {
  v = v.trim();
  if (v === '' || v === '~' || v === 'null') return '';
  const c = v[0];
  if ((c === '"' || c === "'") && v.length > 1 && v[v.length - 1] === c) {
    v = v.slice(1, -1);
    return c === "'" ? v.replace(/''/g, "'") : v.replace(/\\(["\\])/g, '$1');
  }
  // A plain scalar ends at " #" (a trailing comment).
  return v.replace(/\s+#.*$/, '');
}

const errors = [];
let text;
try {
  text = readFileSync(file, 'utf8');
} catch (e) {
  console.error(`read-eol: cannot read ${file}: ${e.message}`);
  process.exit(1);
}

const entries = [];
let seenTop = false;
let cur = null;
text.split('\n').forEach((raw, i) => {
  const at = `${file}:${i + 1}`;
  const line = raw.replace(/\s+$/, '');
  if (line === '' || /^\s*#/.test(line)) return;
  let m;
  if ((m = /^end-of-life:\s*(\[\s*\])?$/.exec(line))) {
    if (seenTop) errors.push(`${at}: end-of-life: given twice`);
    seenTop = true;
    return;
  }
  if (!seenTop) {
    errors.push(`${at}: expected "end-of-life:" first`);
    return;
  }
  if ((m = /^ {2}- ([a-z-]+):(.*)$/.exec(line))) {
    cur = { line: i + 1 };
    entries.push(cur);
  } else if ((m = /^ {4}([a-z-]+):(.*)$/.exec(line))) {
    if (!cur) {
      errors.push(`${at}: field outside an entry`);
      return;
    }
  } else {
    errors.push(`${at}: not a "  - key: value" or "    key: value" line`);
    return;
  }
  const [, key, value] = m;
  if (!KEYS.has(key)) errors.push(`${at}: unknown key "${key}"`);
  else if (key in cur) errors.push(`${at}: "${key}" given twice`);
  else cur[key] = unquote(value);
});
if (!seenTop) errors.push(`${file}: no "end-of-life:" list`);

const seen = new Map();
for (const e of entries) {
  const at = `${file}:${e.line}`;
  if (!e.id || !ID.test(e.id)) errors.push(`${at}: id "${e.id ?? ''}" is not a valid Flatpak id`);
  else if (seen.has(e.id)) errors.push(`${at}: ${e.id} is already listed on line ${seen.get(e.id)}`);
  else seen.set(e.id, e.line);
  const d = e.date ?? '';
  if (!/^\d{4}-\d{2}-\d{2}$/.test(d) || Number.isNaN(Date.parse(`${d}T00:00:00Z`)) ||
      new Date(`${d}T00:00:00Z`).toISOString().slice(0, 10) !== d) {
    errors.push(`${at}: date "${d}" is not a YYYY-MM-DD day`);
  }
  if (!e.reason) errors.push(`${at}: reason is empty`);
  else if (/[\t\r]/.test(e.reason)) errors.push(`${at}: reason has a tab or carriage return`);
  if (e.rebase !== undefined && e.rebase !== '') {
    if (!ID.test(e.rebase)) errors.push(`${at}: rebase "${e.rebase}" is not a valid Flatpak id`);
    else if (e.rebase === e.id) errors.push(`${at}: rebase names the id itself`);
  }
  if (e.retain !== undefined && e.retain !== '' && e.retain !== 'none') {
    errors.push(`${at}: retain is "${e.retain}"; the only value is none`);
  }
}

if (errors.length) {
  for (const e of errors) console.error(`read-eol: ${e}`);
  process.exit(1);
}
for (const e of entries) {
  process.stdout.write([e.id, e.date, e.retain || '-', e.rebase || '-', e.reason].join('\t') + '\n');
}
