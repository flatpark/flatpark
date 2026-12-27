#!/usr/bin/env node
// Read a flatpak manifest and print the runtime plus the extra-data sources
// that apply to one arch, as tab-separated lines a shell can read:
//
//   runtime<TAB><id><TAB><version>
//   extra<TAB><filename><TAB><url><TAB><sha256><TAB><size>
//
// Like read-descriptor.mjs this is NOT a general YAML parser. Manifests here
// are generated and reviewed against a fixed shape, so we extract the few keys
// check-apply-extra.sh needs and stay dependency-free.
//
// Usage: read-extra-data.mjs <manifest.yml> <arch>
//        read-extra-data.mjs --pins < <id><TAB><manifest.yml><TAB><arch> lines
//
// --pins reads many manifests in one process (the link check lists every pin
// in the catalog; a node start per app and arch was most of its setup) and
// prints `<id><TAB><url><TAB><size>` per extra-data source. A manifest it
// cannot read is reported on stderr and the exit code is 1, after the rest.
import { readFileSync } from 'node:fs';

const strip = (v) => v.trim().replace(/^["'](.*)["']$/, '$1');

class ManifestError extends Error {}

// { runtime, runtimeVersion, extras: [{filename, url, sha256, size}] } for arch.
function readManifest(file, arch) {
  let lines;
  try {
    lines = readFileSync(file, 'utf8').split('\n');
  } catch (e) {
    throw new ManifestError(`cannot read ${file}: ${e.message || e}`);
}

let runtime = '';
let runtimeVersion = '';
const sources = [];
let cur = null;
let inArches = false;

for (const raw of lines) {
  const t = raw.trim();
  if (!t || t.startsWith('#')) continue;

  let m;
  // Top-level keys only: a nested `runtime:` under build-options must not win.
  if (!/^\s/.test(raw)) {
    if ((m = raw.match(/^runtime:\s*(.+)$/))) runtime = strip(m[1]);
    else if ((m = raw.match(/^runtime-version:\s*(.+)$/))) runtimeVersion = strip(m[1]);
  }

  if (t === '- type: extra-data') {
    cur = { arches: [] };
    sources.push(cur);
    inArches = false;
    continue;
  }
  // Any other list entry ends the record we were filling.
  if (t.startsWith('- type:')) {
    cur = null;
    inArches = false;
    continue;
  }
  if (!cur) continue;

  if (t === 'only-arches:') { inArches = true; continue; }
  // Flow style, `only-arches: [x86_64]`, as hand-written manifests often have it.
  if ((m = t.match(/^only-arches:\s*\[(.*)\]$/))) {
    cur.arches.push(...m[1].split(',').map(strip).filter(Boolean));
    inArches = false;
    continue;
  }
  if (inArches && (m = t.match(/^-\s*(\S+)$/))) { cur.arches.push(strip(m[1])); continue; }
  inArches = false;

  if ((m = t.match(/^filename:\s*(.+)$/))) cur.filename = strip(m[1]);
  else if ((m = t.match(/^url:\s*(.+)$/))) cur.url = strip(m[1]);
  else if ((m = t.match(/^sha256:\s*(.+)$/))) cur.sha256 = strip(m[1]);
  else if ((m = t.match(/^size:\s*(.+)$/))) cur.size = strip(m[1]);
}

if (!runtime || !runtimeVersion) {
  throw new ManifestError(`${file}: no top-level runtime / runtime-version`);
}

const extras = [];
for (const s of sources) {
  if (s.arches.length && !s.arches.includes(arch)) continue;
  if (!s.filename || !s.url || !s.sha256 || !s.size) {
    throw new ManifestError(`${file}: extra-data source missing filename/url/sha256/size`);
  }
  extras.push(s);
}
return { runtime, runtimeVersion, extras };
}

const args = process.argv.slice(2);
if (args[0] === '--pins') {
  let rc = 0;
  const out = [];
  for (const line of readFileSync(0, 'utf8').split('\n')) {
    if (!line) continue;
    const [id, file, arch] = line.split('\t');
    try {
      for (const s of readManifest(file, arch).extras) out.push(`${id}\t${s.url}\t${s.size}`);
    } catch (e) {
      if (!(e instanceof ManifestError)) throw e;
      process.stderr.write(`${id}: ${e.message}\n`);
      rc = 1;
    }
  }
  if (out.length) process.stdout.write(out.join('\n') + '\n');
  process.exit(rc);
}

const [file, arch] = args;
if (!file || !arch) {
  process.stderr.write('usage: read-extra-data.mjs <manifest.yml> <arch>\n');
  process.exit(2);
}
try {
  const { runtime, runtimeVersion, extras } = readManifest(file, arch);
  const out = [`runtime\t${runtime}\t${runtimeVersion}`];
  for (const s of extras) out.push(`extra\t${s.filename}\t${s.url}\t${s.sha256}\t${s.size}`);
  process.stdout.write(out.join('\n') + '\n');
} catch (e) {
  if (!(e instanceof ManifestError)) throw e;
  process.stderr.write(`${e.message}\n`);
  process.exit(1);
}
