#!/usr/bin/env node
// Read a FlatPark registry descriptor (flatpark.yml) and print shell
// assignments for the fields the publish pipeline needs. Output is single-quoted
// and safe to `eval` in bash.
//
// This is NOT a general YAML parser: the descriptor schema is small and
// controlled, so we extract exactly the known paths (id, name, summary,
// website, source_url, build.{manifest,branch,mode,extends,shared,arches},
// catalog.{category,subcategories,tags},
// developer.{type,github,url,name},
// update.{command,auto,review,major_review}). Keeping it dependency-free means the core bash pipeline only
// needs `node`, not an npm install.
//
//   read-descriptor.mjs <flatpark.yml>          assignments for one descriptor
//   read-descriptor.mjs --cache <flatpark.yml>... one `_FP_DESC_CACHE[<path>]=...`
//       line per readable descriptor, for load_app (scripts/lib/common.sh) to
//       eval once instead of starting node per app: a catalog-wide loop paid
//       ~0.1 s of node start-up per app per call. A descriptor that fails is
//       left out, so load_app reads it on its own and reports the error.
import { readFileSync, realpathSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

function unquote(v) {
  v = v.trim();
  if (v === '' || v === '~' || v === 'null') return '';
  const c = v[0];
  if ((c === '"' || c === "'") && v[v.length - 1] === c) return v.slice(1, -1);
  return v;
}

// The architectures FlatPark builds and publishes. build.arches is an opt-in:
// an app ships x86_64 only until its descriptor lists aarch64 too, which is
// the same promise as Flathub's only-arches in flathub.json.
const KNOWN_ARCHES = ['x86_64', 'aarch64'];

export class DescriptorError extends Error {}
const fail = (msg) => {
  throw new DescriptorError(msg);
};

function sq(v) {
  return "'" + String(v == null ? '' : v).replace(/'/g, "'\\''") + "'";
}

/** Shell assignments (`_FP_ID='...'` lines) for one descriptor; throws DescriptorError. */
export function describe(file) {
  return toShell(parse(file));
}

/** The descriptor's fields, checked; throws DescriptorError. */
export function parse(file) {
  let text;
  try {
    text = readFileSync(file, 'utf8');
  } catch (e) {
    fail(`cannot read ${file}: ${e.message || e}`);
  }

  const d = { tags: [], subcategories: [] };
  let section = null; // current top-level block key (build / catalog / ...)
  let inTags = false; // collecting catalog.tags block-list items
  let inSubs = false; // collecting catalog.subcategories block-list items
  let inArches = false; // collecting build.arches block-list items

  // `[a, b]` or `a` -> list; '' -> null (a block list follows).
  function listValue(v) {
    const t = v.replace(/\s+#.*$/, '').trim(); // a trailing YAML comment
    if (t === '') return null;
    if (t === '[]') return [];
    return t.replace(/^\[|\]$/g, '').split(',').map(unquote).filter(Boolean);
  }

  function topScalar(key, val) {
    if (key === 'id') d.id = val;
    else if (key === 'name') d.name = val;
    else if (key === 'summary') d.summary = val;
    else if (key === 'website') d.website = val;
    else if (key === 'source_url') d.source_url = val;
  }

  for (const raw of text.split('\n')) {
    const line = raw.replace(/\r$/, '');
    if (!line.trim() || /^\s*#/.test(line)) continue;
    const indent = line.length - line.replace(/^\s+/, '').length;
    const s = line.trim();

    if (indent === 0) {
      inTags = false;
      inSubs = false;
      inArches = false;
      const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
      if (!m) { section = null; continue; }
      const [, key, val] = m;
      if (val === '') section = key; // a nested block follows
      else { section = null; topScalar(key, unquote(val)); }
      continue;
    }

    if (s.startsWith('- ')) {
      if (section === 'catalog' && inTags) d.tags.push(unquote(s.slice(2)));
      else if (section === 'catalog' && inSubs) d.subcategories.push(unquote(s.slice(2)));
      else if (section === 'build' && inArches) d.arches.push(unquote(s.slice(2)));
      continue;
    }

    const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
    if (!m) continue;
    const [, key, val] = m;
    inArches = false;
    inTags = false;
    inSubs = false;
    if (section === 'build') {
      if (key === 'arches') {
        const list = listValue(val);
        d.arches = list || [];
        inArches = list === null;
      } else if (key === 'manifest') d.manifest = unquote(val);
      else if (key === 'branch') d.branch = unquote(val);
      else if (key === 'mode') d.mode = unquote(val);
      else if (key === 'extends') d.extends = unquote(val);
      else if (key === 'shared') d.shared = unquote(val);
    } else if (section === 'catalog') {
      if (key === 'category') d.category = unquote(val);
      else if (key === 'subcategories') {
        const list = listValue(val);
        d.subcategories = list || [];
        inSubs = list === null;
      } else if (key === 'tags') {
        const t = val.trim();
        if (t === '[]') { d.tags = []; inTags = false; }
        else if (t === '') { inTags = true; } // block list items follow
        else { // inline flow list: [a, b, c]
          d.tags = t.replace(/^\[|\]$/g, '').split(',').map(unquote).filter(Boolean);
          inTags = false;
        }
      }
    } else if (section === 'developer') {
      // The site reads this block for the developer's identity (person,
      // organization or company); keep the four scalar keys as written so the
      // audit can reject unknown ones.
      d.developer ??= {};
      d.developer[key] = unquote(val);
    } else if (section === 'update') {
      if (key === 'command') d.update_command = unquote(val);
      else if (key === 'auto') d.update_auto = unquote(val);
      else if (key === 'review') d.update_review = unquote(val);
      else if (key === 'major_review') d.update_major_review = unquote(val);
    }
    // maintainer / policy blocks are not needed by the build pipeline.
  }

  function required(v, name) {
    if (!v) fail(`descriptor ${file} missing required field: ${name}`);
    return v;
  }
  required(d.id, 'id');
  required(d.name, 'name');
  required(d.summary, 'summary');
  required(d.manifest, 'build.manifest');

  let arches = ['x86_64'];
  if (d.arches) {
    if (!d.arches.length) {
      fail(`descriptor ${file}: build.arches is empty`);
    }
    const unknown = d.arches.filter((a) => !KNOWN_ARCHES.includes(a));
    if (unknown.length) {
      fail(`descriptor ${file}: unknown build.arches ${unknown.join(', ')} (known: ${KNOWN_ARCHES.join(', ')})`);
    }
    // Canonical order and no duplicates, so consumers can compare strings.
    arches = KNOWN_ARCHES.filter((a) => d.arches.includes(a));
  }

  // build.shared: an extension no app owns, which every app that declares its
  // extension point mounts (docs/packagers/extensions.md#shared-extensions). It
  // builds against a stand-in, registry/<id>/<id>.BuildParent.yml, so it can't
  // also name a parent: the build would not know which one to install.
  if (d.shared !== undefined && d.shared !== 'true' && d.shared !== 'false') {
    fail(`descriptor ${file}: build.shared must be true or false, got: ${d.shared}`);
  }
  const shared = d.shared === 'true';
  if (shared && d.extends) {
    fail(`descriptor ${file}: build.shared and build.extends exclude each other`);
  }

  return { ...d, arches, shared };
}

function toShell(d) {
  return [
    `_FP_ID=${sq(d.id)}`,
    `_FP_NAME=${sq(d.name)}`,
    `_FP_SUMMARY=${sq(d.summary)}`,
    `_FP_BRANCH=${sq(d.branch || '')}`,
    `_FP_MANIFEST=${sq(d.manifest)}`,
    `_FP_MODE=${sq(d.mode || '')}`,
    `_FP_EXTENDS=${sq(d.extends || '')}`,
    `_FP_SHARED=${sq(d.shared ? 'true' : '')}`,
    `_FP_ARCHES=${sq(d.arches.join(' '))}`,
    `_FP_CATEGORY=${sq(d.category || '')}`,
    `_FP_TAGS=${sq((d.tags || []).join(', '))}`,
    `_FP_WEBSITE=${sq(d.website || '')}`,
    `_FP_SOURCE_URL=${sq(d.source_url || '')}`,
    `_FP_UPDATE_COMMAND=${sq(d.update_command || '')}`,
    `_FP_UPDATE_AUTO=${sq(d.update_auto === 'false' ? 'false' : 'true')}`,
    `_FP_UPDATE_REVIEW=${sq(d.update_review || '')}`,
    `_FP_UPDATE_MAJOR_REVIEW=${sq(d.update_major_review === 'false' ? 'false' : 'true')}`,
  ].join('\n');
}

const isMain = process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url);
const args = isMain ? process.argv.slice(2) : [];
if (args[0] === '--cache') {
  const lines = [];
  for (const file of args.slice(1)) {
    try {
      lines.push(`_FP_DESC_CACHE[${sq(file)}]=${sq(describe(file))}`);
    } catch (e) {
      if (!(e instanceof DescriptorError)) throw e;
    }
  }
  process.stdout.write(lines.length ? lines.join('\n') + '\n' : '');
} else if (isMain) {
  const file = args[0];
  if (!file) {
    process.stderr.write('usage: read-descriptor.mjs <flatpark.yml> | --cache <flatpark.yml>...\n');
    process.exit(2);
  }
  try {
    process.stdout.write(describe(file) + '\n');
  } catch (e) {
    if (!(e instanceof DescriptorError)) throw e;
    process.stderr.write(`${e.message}\n`);
    process.exit(1);
  }
}
