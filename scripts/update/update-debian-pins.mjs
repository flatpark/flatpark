#!/usr/bin/env node
// Re-pin the Debian packages an app carries as extra-data.
//
//   node scripts/update/update-debian-pins.mjs [<app-id>...]      # default: every app
//
// Why this is its own script. A handful of apps need a command-line program that
// neither the runtime nor the vendor's own payload ships, and the cheapest honest
// source for one is the distribution's own binary package, pinned as a second
// extra-data source. Debian keeps exactly one version of a package per suite in
// the pool: the moment a new upload supersedes it, the file this manifest points
// at is gone, and every *new* install of the app fails on the download. Existing
// installs are unaffected — they already have the bytes — which is precisely why
// nobody notices.
//
// update-check.yml cannot do this job. It runs the app's own resolver and
// short-circuits on the app's version (update-pins.mjs exits 10 when upstream
// hasn't moved), so a Debian-side upload is invisible to it for as long as the
// app itself stays put. This script is driven by the distribution instead, and
// touches nothing else.
//
// The manifest marks the block, and the suite and components to resolve against:
//
//   # BEGIN MANAGED DEBIAN sid main
//   - type: extra-data
//     filename: libidn12.deb
//     ...
//   # END MANAGED DEBIAN
//
// `filename` minus `.deb` is the binary package name — that is the whole contract.
// The signed InRelease authenticates the package index. The index supplies the
// URL, SHA-256 and size for each pin, so the packages themselves are not fetched.
//
// Prints one line per change, and exits 0 whether or not anything moved. A
// missing package in the suite is an error (exit 1): silently keeping a stale pin
// is the failure this script exists to prevent.
import { readFileSync, writeFileSync, readdirSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { gunzipSync } from 'node:zlib';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { fetchPublic } from '../lib/public-http.mjs';

const REGISTRY = process.env.REGISTRY_DIR || fileURLToPath(new URL('../../registry/', import.meta.url));
const MIRROR = (process.env.DEBIAN_MIRROR || 'https://deb.debian.org/debian').replace(/\/$/, '');
const KEYRING = resolve(process.env.DEBIAN_KEYRING || '/usr/share/keyrings/debian-archive-keyring.gpg');
const MAX_RELEASE_SIZE = 1024 * 1024;
// Stable main can omit Valid-Until and keep the same Release until a point release.
const MAX_AGE_WITHOUT_EXPIRY = 90 * 24 * 60 * 60 * 1000;
const BEGIN = /^(\s*)#\s*BEGIN MANAGED DEBIAN\s+(\S+)\s+(\S+)\s*$/;
const END = /^\s*#\s*END MANAGED DEBIAN\s*$/;

async function download(path, limit) {
  const url = `${MIRROR}/${path}`;
  const res = await fetchPublic(url, { httpsOnly: new URL(url).protocol === 'https:', signal: AbortSignal.timeout(120_000) });
  if (!res.ok || !res.body) {
    await res.body?.cancel();
    throw new Error(`HTTP ${res.status} for ${url}`);
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of res.body) {
    size += chunk.length;
    if (size > limit) throw new Error(`Debian metadata exceeds ${limit} bytes for ${path}`);
    chunks.push(chunk);
  }
  return Buffer.concat(chunks, size);
}

const releaseCache = new Map();
async function release(suite) {
  if (releaseCache.has(suite)) return releaseCache.get(suite);
  const input = await download(`dists/${suite}/InRelease`, MAX_RELEASE_SIZE);
  const signed = spawnSync('gpgv', ['--keyring', KEYRING, '--output', '-', '-'], {
    input, encoding: 'utf8',
  });
  if (signed.error || signed.status !== 0) {
    throw new Error(`could not verify Debian ${suite} InRelease`, { cause: signed.error || signed.stderr });
  }
  const now = Date.now();
  const date = Date.parse(/^Date:[ \t]*(.*)$/mi.exec(signed.stdout)?.[1]);
  if (!Number.isFinite(date) || date > now + 60_000) {
    throw new Error(`invalid Date in Debian ${suite} InRelease`);
  }
  const validUntil = /^Valid-Until:[ \t]*(.*)$/mi.exec(signed.stdout);
  const expires = validUntil ? Date.parse(validUntil[1]) : date + MAX_AGE_WITHOUT_EXPIRY;
  if (!(expires > now)) throw new Error(`expired Debian ${suite} InRelease`);
  const releaseSuite = /^(?:Suite|Codename): (.+)$/gm;
  if (![...signed.stdout.matchAll(releaseSuite)].some((m) => m[1] === suite)) {
    throw new Error(`Debian InRelease does not match ${suite}`);
  }
  const section = /^SHA256:\r?\n((?:[ \t][^\n]+\n?)+)/m.exec(signed.stdout)?.[1] || '';
  const hashes = new Map([...section.matchAll(/^[ \t]+([a-f0-9]{64})[ \t]+(\d+)[ \t]+(\S+)[ \t\r]*$/gm)]
    .map(([, sha256, size, path]) => [path, { sha256, size: Number(size) }]));
  const metadata = { hashes, byHash: /^Acquire-By-Hash: yes$/m.test(signed.stdout) };
  releaseCache.set(suite, metadata);
  return metadata;
}

const indexCache = new Map();
async function index(suite, component) {
  if (![suite, component].every((part) => /^[a-z0-9][a-z0-9-]*$/.test(part))) {
    throw new Error('invalid Debian suite or component');
  }
  const key = `${suite}/${component}`;
  if (indexCache.has(key)) return indexCache.get(key);
  const dir = `${component}/binary-amd64`;
  const metadata = await release(suite);
  const expected = metadata.hashes.get(`${dir}/Packages.gz`);
  if (!expected) throw new Error(`no signed Debian index hash for ${key}`);
  const file = metadata.byHash ? `by-hash/SHA256/${expected.sha256}` : 'Packages.gz';
  const bytes = await download(`dists/${suite}/${dir}/${file}`, expected.size);
  if (bytes.length !== expected.size || createHash('sha256').update(bytes).digest('hex') !== expected.sha256) {
    throw new Error(`Debian index does not match signed InRelease for ${key}`);
  }
  const text = gunzipSync(bytes).toString('utf8');
  const map = new Map();
  for (const para of text.split('\n\n')) {
    const name = /^Package: (.+)$/m.exec(para);
    const file = /^Filename: (.+)$/m.exec(para);
    const sha = /^SHA256: (.+)$/m.exec(para);
    const size = /^Size: (.+)$/m.exec(para);
    const version = /^Version: (.+)$/m.exec(para);
    if (!name || !file || !sha || !size) continue;
    map.set(name[1].trim(), {
      url: `${MIRROR}/${file[1].trim()}`,
      sha256: sha[1].trim(),
      size: size[1].trim(),
      version: version ? version[1].trim() : '?',
    });
  }
  indexCache.set(key, map);
  return map;
}

const ids = process.argv.slice(2).length
  ? process.argv.slice(2)
  : readdirSync(REGISTRY).filter((d) => existsSync(join(REGISTRY, d, 'flatpark.yml')));

const updates = new Map();
const changes = [];
for (const id of ids) {
  if (!/^[\w-][\w.-]*$/.test(id)) throw new Error('invalid registry app id');
  const dir = join(REGISTRY, id);
  const manifest = join(dir, `${id}.yml`);
  if (!existsSync(manifest)) continue;
  const lines = readFileSync(manifest, 'utf8').split('\n');
  const start = lines.findIndex((l) => BEGIN.test(l));
  if (start < 0) continue;
  const end = lines.findIndex((l, i) => i > start && END.test(l));
  if (end < 0) throw new Error(`${id}: MANAGED DEBIAN block is not closed`);
  const [, indent, suite, componentList] = BEGIN.exec(lines[start]);

  // Read the block the way read-descriptor does — a line scan, not a YAML parse.
  const entries = [];
  let cur = null;
  for (const raw of lines.slice(start + 1, end)) {
    const t = raw.trim();
    if (t.startsWith('- type:')) { cur = { arches: [] }; entries.push(cur); continue; }
    if (!cur) continue;
    let m;
    if ((m = /^filename:\s*(.+)$/.exec(t))) cur.filename = m[1].trim();
    else if ((m = /^url:\s*(.+)$/.exec(t))) cur.url = m[1].trim();
    else if ((m = /^sha256:\s*(.+)$/.exec(t))) cur.sha256 = m[1].trim();
    else if ((m = /^size:\s*(.+)$/.exec(t))) cur.size = m[1].trim();
    // only-arches as a block list or in flow style (`only-arches: [x86_64]`).
    else if ((m = /^only-arches:\s*\[(.*)\]$/.exec(t))) {
      cur.arches.push(...m[1].split(',').map((a) => a.trim().replace(/^["'](.*)["']$/, '$1')).filter(Boolean));
    }
    else if ((m = /^-\s*(\S+)$/.exec(t))) cur.arches.push(m[1].trim());
  }

  const out = [];
  let touched = false;
  for (const e of entries) {
    if (!e.filename || !e.filename.endsWith('.deb')) {
      throw new Error(`${id}: MANAGED DEBIAN entries must be named <package>.deb, got ${e.filename}`);
    }
    const pkg = e.filename.slice(0, -4);
    let found = null;
    for (const component of componentList.split(',')) {
      const map = await index(suite, component.trim());
      if (map.has(pkg)) { found = map.get(pkg); break; }
    }
    if (!found) throw new Error(`${id}: ${pkg} is not in ${suite} (${componentList})`);
    if (found.url !== e.url || found.sha256 !== e.sha256 || found.size !== e.size) {
      changes.push(`${id}: ${pkg} -> ${found.version}`);
      touched = true;
    }
    const arches = e.arches.length ? e.arches : ['x86_64'];
    out.push(`${indent}- type: extra-data`);
    out.push(`${indent}  filename: ${e.filename}`);
    out.push(`${indent}  only-arches:`);
    for (const a of arches) out.push(`${indent}    - ${a}`);
    out.push(`${indent}  url: ${found.url}`);
    out.push(`${indent}  sha256: ${found.sha256}`);
    out.push(`${indent}  size: ${found.size}`);
  }
  if (touched) {
    updates.set(manifest, [...lines.slice(0, start + 1), ...out, ...lines.slice(end)].join('\n'));
  }
}
for (const [manifest, contents] of updates) writeFileSync(manifest, contents);
console.log(changes.length ? changes.join('\n') : 'debian pins: up to date');
