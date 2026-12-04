#!/usr/bin/env node
// Validate explicitly managed dependencies. Other extra-data is intentionally
// out of scope (vendor payloads, Debian, prebuilt and manual pins).
import { readFileSync, readdirSync } from 'node:fs';
import { join, resolve, relative, isAbsolute, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
export const ROOT = fileURLToPath(new URL('../', import.meta.url));
export const key = (s) => `${s.filename}:${s.arch}`;
const fail = (m) => { throw new Error(m); };
const value = (s) => s.trim().replace(/^(['"])(.*)\1$/, '$2');

// Read the repository's fixed manifest shape, retaining exact line locations.
// Fail closed for managed blocks with unexpected fields or ambiguous arches.
export function parseManifest(text) {
  const lines = text.split('\n'), blocks = new Map(), sources = [];
  let block = null, cur = null, arches = false;
  for (const [i, line] of lines.entries()) {
    const t = line.trim();
    const begin = t.match(/^# BEGIN MANAGED (EXTRA-DATA|DEBIAN(?: .+)?|DEPENDENCY ([a-z0-9-]+))$/);
    if (begin) {
      if (block) fail(`nested managed block at line ${i + 1}`);
      block = begin[2] ? `dependency:${begin[2]}` : begin[1].split(' ')[0];
      if (blocks.has(block)) fail(`duplicate managed block ${block}`);
      blocks.set(block, []); cur = null; continue;
    }
    const end = t.match(/^# END MANAGED (EXTRA-DATA|DEBIAN|DEPENDENCY)$/);
    if (end) {
      if (!block || (end[1] === 'DEPENDENCY' ? !block.startsWith('dependency:') : block !== end[1])) fail(`unmatched managed block end at line ${i + 1}`);
      block = null; cur = null; continue;
    }
    if (!t || t.startsWith('#')) continue;
    if (t.startsWith('- type:')) {
      cur = null; arches = false;
      if (t === '- type: extra-data') {
        cur = { block, arches: [], fields: {}, line: i };
        sources.push(cur); if (block) blocks.get(block).push(cur);
      } else if (block?.startsWith('dependency:')) fail(`non-extra-data in ${block}`);
      continue;
    }
    if (!cur) { if (block?.startsWith('dependency:')) fail(`unexpected line in ${block}: ${t}`); continue; }
    if (t === 'only-arches:') { arches = true; continue; }
    let m;
    if (arches && (m = t.match(/^-\s+(\S+)$/))) { cur.arches.push(value(m[1])); continue; }
    arches = false;
    if ((m = t.match(/^only-arches:\s*\[([^\]]+)\]$/))) { cur.arches = m[1].split(',').map(value); continue; }
    if ((m = t.match(/^(filename|url|sha256|size):\s*(.+)$/))) {
      if (Object.hasOwn(cur.fields, m[1]) && cur.block?.startsWith('dependency:')) fail(`duplicate field ${m[1]} in ${cur.block}`);
      // Explicit assignments keep manifest input from selecting object properties.
      const v = value(m[2]);
      switch (m[1]) {
        case 'filename': cur.filename = v; cur.fields.filename = i; break;
        case 'url': cur.url = v; cur.fields.url = i; break;
        case 'sha256': cur.sha256 = v; cur.fields.sha256 = i; break;
        case 'size': cur.size = v; cur.fields.size = i; break;
      }
      continue;
    }
    if (cur.block?.startsWith('dependency:')) fail(`unexpected field in ${cur.block}: ${t}`);
  }
  if (block) fail(`unclosed ${block}`);
  for (const s of sources) if (s.arches.length === 1) s.arch = s.arches[0];
  return { lines, sources, blocks };
}

const validName = /^[A-Za-z0-9_.-]+$/;
const isRepo = (r) => typeof r === 'string' && /^[\w.-]+\/[\w.-]+$/.test(r) && r.split('/').every(p => p !== '.' && p !== '..');
const isProject = (p) => typeof p === 'string' && /^[A-Za-z0-9](?:[A-Za-z0-9_.-]*[A-Za-z0-9])?$/.test(p);
// Same controlled descriptor shape used by read-descriptor.mjs and
// audit-descriptor.mjs. Only build.manifest is needed here; upstream.manifest
// and the app directory's name are not substitutes for it.
function manifestPath(dir, descriptor) {
  let section = '', name;
  for (const raw of descriptor.split('\n')) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    if (!/^\s/.test(raw)) { section = /^build:\s*$/.test(raw) ? 'build' : ''; continue; }
    const m = section === 'build' && line.match(/^manifest:\s*(.+)$/);
    if (m) { if (name !== undefined) fail(`${dir}: duplicate build.manifest`); name = value(m[1]); }
  }
  if (!name || isAbsolute(name)) fail(`${dir}: invalid build.manifest`);
  const path = resolve(dir, name), rel = relative(dir, path);
  if (!rel || rel === '..' || rel.startsWith(`..${sep}`)) fail(`${dir}: build.manifest escapes app directory`);
  return path;
}
function readOptional(path) {
  try { return readFileSync(path, 'utf8'); }
  catch (e) { if (e.code === 'ENOENT') return null; throw e; }
}
export function loadCoverage(root = ROOT) {
  const config = [], apps = new Map();
  // Discover opt-in policies in the same registry directories as descriptors.
  // IDs are local to an app, so different apps may use the same dependency.
  for (const dir of readdirSync(join(root, 'registry'), { withFileTypes: true }).sort((a,b) => a.name.localeCompare(b.name))) {
    if (!dir.isDirectory()) continue;
    const appDir = join(root, 'registry', dir.name);
    const local = readOptional(join(appDir, 'dependencies.json'));
    const descriptor = readOptional(join(appDir, 'flatpark.yml'));
    if (descriptor === null) {
      if (local !== null) fail(`${dir.name}: dependencies.json without flatpark.yml`);
      continue;
    }
    const path = manifestPath(appDir, descriptor);
    const text = readFileSync(path, 'utf8');
    if (local === null && !text.includes('# BEGIN MANAGED DEPENDENCY')) continue;
    const entries = new Map();
    if (local !== null) {
      const policies = JSON.parse(local);
      if (!Array.isArray(policies) || !policies.length) fail(`${dir.name}: dependency config must be a nonempty array`);
      for (const d of policies) {
        if (!d || typeof d !== 'object' || 'app' in d || !/^[a-z0-9-]+$/.test(d.id || '') || entries.has(d.id) || !Array.isArray(d.sources) || !d.sources.length) fail(`${dir.name}: invalid or duplicate dependency: ${d?.id}`);
        if (!['github', 'pypi', 'node', 'android-platform-tools'].includes(d.provider)) fail(`${dir.name}/${d.id}: unknown provider`);
        if (d.provider === 'github' && !isRepo(d.repo)) fail(`${d.id}: invalid GitHub repo`);
        if (d.tagFormat !== undefined && (d.provider !== 'github' || d.tagFormat !== 'ghostscript' || d.repo !== 'ArtifexSoftware/ghostpdl-downloads')) fail(`${d.id}: invalid tag format`);
        if (d.provider === 'pypi' && (!isProject(d.project) || !/^-[\w.-]+\.whl$/.test(d.wheelSuffix || ''))) fail(`${d.id}: invalid wheel selector`);
        if (d.series !== undefined && (d.provider !== 'pypi' || typeof d.series !== 'string' || !/^\d+(?:\.\d+)*$/.test(d.series))) fail(`${d.id}: invalid series`);
        if (d.provider === 'node' && (!Number.isInteger(d.major) || d.major < 1)) fail(`${d.id}: invalid major`);
        if (d.provider === 'android-platform-tools' && (d.sources.length !== 1 || d.sources[0]?.arch !== 'x86_64' || d.sources[0]?.filename !== 'platform-tools.zip')) fail(`${d.id}: invalid Android platform-tools source`);
        const keys = new Set();
        for (const s of d.sources) {
          if (!s || !validName.test(s.filename || '') || !['x86_64', 'aarch64'].includes(s.arch) || keys.has(key(s))) fail(`${d.id}: invalid or duplicate source`);
          if (d.provider === 'github' && !/^[\w.{}-]+$/.test(s.asset || '')) fail(`${d.id}: invalid asset selector`);
          keys.add(key(s));
        }
        const entry = { ...d, app: dir.name };
        entries.set(d.id, entry); config.push(entry);
      }
    }
    const parsed = parseManifest(text);
    apps.set(dir.name, { ...parsed, path, text });
    for (const [block, pins] of parsed.blocks) {
      if (!block.startsWith('dependency:')) continue;
      const id = block.slice('dependency:'.length), d = entries.get(id);
      if (!d) fail(`${dir.name}: unconfigured marker ${id}`);
      if (pins.length !== d.sources.length) fail(`${id}: source count differs from config`);
      for (const s of d.sources) {
        const same = parsed.sources.filter(p => p.filename === s.filename && (!p.arches.length || p.arches.includes(s.arch)));
        if (same.length !== 1 || same[0].block !== block || same[0].arch !== s.arch) fail(`${id}: missing, overlapping or ambiguous source ${key(s)}`);
        const p = same[0];
        if (!/^https:\/\/[^\s]+$/.test(p.url || '') || !/^[0-9a-f]{64}$/.test(p.sha256 || '') || !/^[1-9]\d*$/.test(p.size || '')) fail(`${id}: invalid existing pin ${key(s)}`);
      }
    }
    for (const d of entries.values()) if (!parsed.blocks.has(`dependency:${d.id}`)) fail(`${d.id}: missing managed block in ${dir.name}`);
  }
  return { config, apps };
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { const { config } = loadCoverage(); console.log(`dependency coverage: ${config.length} policies, ${config.reduce((n, d) => n + d.sources.length, 0)} pins`); }
  catch (e) { console.error(`dependency coverage: ${e.message}`); process.exitCode = 1; }
}
