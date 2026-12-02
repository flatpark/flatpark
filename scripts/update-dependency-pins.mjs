#!/usr/bin/env node
// Refresh only explicitly managed third-party extra-data, independently of
// app version. No AppStream changes. Usage: [--dry-run] [app-id/dependency-id ...].
// An unqualified dependency ID is accepted when unique in the registry.
import { writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ROOT, key, loadCoverage } from './check-dependency-coverage.mjs';

const GH = 'https://api.github.com';
const fail = (m) => { throw new Error(m); };
const sha = (s) => /^[0-9a-f]{64}$/.test(s || '');
const numeric = (v) => /^\d+(?:\.\d+)*$/.test(v || '');
export function compareVersions(a, b) {
  if (!numeric(a) || !numeric(b)) fail(`unsupported stable version: ${a}, ${b}`);
  const x = a.split('.').map(Number), y = b.split('.').map(Number);
  for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
  return 0;
}
const unique = (list, label) => { if (list.length !== 1) fail(`${label}: expected one match, got ${list.length}`); return list[0]; };
const basename = (url) => new URL(url).pathname.split('/').pop();
function urlOn(url, host) {
  const u = new URL(url);
  if (u.protocol !== 'https:' || u.hostname !== host || u.port || u.username || u.password || u.search || u.hash || /\s/.test(url)) fail(`unexpected download URL: ${url}`);
  return url;
}
async function request(url, github = false) {
  const headers = github ? { accept: 'application/vnd.github+json', ...(process.env.GITHUB_TOKEN ? { authorization: `Bearer ${process.env.GITHUB_TOKEN}` } : {}) } : {};
  const r = await fetch(url, { headers, signal: AbortSignal.timeout(180_000), redirect: github ? 'error' : 'follow' });
  if (!r.ok) fail(`HTTP ${r.status}: ${url}`);
  return r;
}
export const defaultIO = {
  json: async (url) => (await request(url, new URL(url).hostname === 'api.github.com')).json(),
  text: async (url) => (await request(url)).text(),
  download: async (url) => {
    const r = await request(url), h = createHash('sha256'); let size = 0;
    for await (const chunk of r.body) { h.update(chunk); size += chunk.length; }
    return { sha256: h.digest('hex'), size };
  },
};
function releaseVersion(tag) {
  const v = String(tag || '').replace(/^v/, '');
  if (!numeric(v)) fail(`not a numeric stable tag: ${tag}`);
  return v;
}
function ghTag(url, repo) {
  urlOn(url, 'github.com');
  const prefix = `/${repo}/releases/download/`, path = new URL(url).pathname;
  if (!path.toLowerCase().startsWith(prefix.toLowerCase())) fail(`not a release asset from ${repo}: ${url}`);
  const parts = path.slice(prefix.length).split('/');
  if (parts.length !== 2) fail(`unexpected release asset URL: ${url}`);
  return decodeURIComponent(parts[0]);
}
function candidate(url, version, digest, size) {
  if (digest != null && !sha(digest)) fail(`invalid upstream SHA256: ${url}`);
  if (size != null && (!Number.isSafeInteger(size) || size <= 0)) fail(`invalid upstream size: ${url}`);
  return { url, version, sha256: digest, size };
}
async function github(d, io) {
  const rel = await io.json(`${GH}/repos/${d.repo}/releases/latest`);
  if (rel.draft !== false || rel.prerelease !== false) fail(`${d.id}: unexpected release`);
  const v = releaseVersion(rel.tag_name);
  return d.sources.map(s => {
    const name = s.asset.replaceAll('{version}', v);
    const a = unique((rel.assets || []).filter(a => a.name === name), `${d.id}/${s.arch} ${name}`);
    if (ghTag(a.browser_download_url, d.repo) !== rel.tag_name || basename(a.browser_download_url) !== name) fail(`${d.id}: mismatched asset URL`);
    const digest = a.digest == null ? undefined : String(a.digest).replace(/^sha256:/, '');
    return candidate(a.browser_download_url, v, digest, a.size);
  });
}
async function pypi(d, io) {
  const data = await io.json(`https://pypi.org/pypi/${d.project}/json`);
  // Project's latest release can drop this Python ABI. Select newest stable,
  // non-yanked compatible wheel, not simply info.version.
  for (const v of Object.keys(data.releases || {}).filter(numeric).sort((a,b) => compareVersions(b,a))) {
    const name = `${d.project}-${v}${d.wheelSuffix}`;
    const files = data.releases[v].filter(f => f.filename === name && f.packagetype === 'bdist_wheel' && f.yanked === false);
    if (!files.length) continue;
    const f = unique(files, name);
    if (basename(urlOn(f.url, 'files.pythonhosted.org')) !== name || !sha(f.digests?.sha256)) fail(`${name}: unexpected wheel metadata`);
    return [candidate(f.url, v, f.digests.sha256, f.size)];
  }
  fail(`${d.id}: no compatible stable wheel`);
}
const nodeArch = { x86_64: 'x64', aarch64: 'arm64' };
async function node(d, io) {
  const releases = await io.json('https://nodejs.org/dist/index.json');
  const versions = releases.filter(r => typeof r.lts === 'string' && r.lts && numeric(r.version?.slice(1)) && r.version.startsWith(`v${d.major}.`) && d.sources.every(s => r.files?.includes(`linux-${nodeArch[s.arch]}`))).sort((a,b) => compareVersions(b.version.slice(1),a.version.slice(1)));
  if (!versions.length) fail(`${d.id}: no matching LTS release`);
  const v = versions[0].version;
  const checksums = await io.text(`https://nodejs.org/dist/${v}/SHASUMS256.txt`);
  return d.sources.map(s => {
    const name = `node-${v}-linux-${nodeArch[s.arch]}.tar.xz`;
    const hashes = checksums.split(/\r?\n/).map(l => l.trim().split(/\s+/)).filter(p => p[1] === name || p[1] === `*${name}`);
    const digest = unique(hashes, name)[0];
    if (!sha(digest)) fail(`${name}: invalid checksum`);
    return candidate(`https://nodejs.org/dist/${v}/${name}`, v.slice(1), digest);
  });
}
export async function resolveDependency(d, app, io = defaultIO) {
  switch (d.provider) {
    case 'github': return github(d, io);
    case 'pypi': return pypi(d, io);
    case 'node': return node(d, io);
    default: fail(`unknown provider: ${d.provider}`);
  }
}
function currentVersion(d, p) {
  switch (d.provider) {
    case 'github': return releaseVersion(ghTag(p.url, d.repo));
    case 'pypi': {
      const name = basename(urlOn(p.url, 'files.pythonhosted.org')), prefix = `${d.project}-`;
      if (!name.startsWith(prefix) || !name.endsWith(d.wheelSuffix)) fail(`${d.id}: unexpected current wheel`);
      return name.slice(prefix.length, -d.wheelSuffix.length);
    }
    case 'node': {
      const m = urlOn(p.url, 'nodejs.org').match(/\/dist\/v(\d+(?:\.\d+)+)\/node-v\1-linux-(?:x64|arm64)\.tar\.xz$/);
      if (!m || Number(m[1].split('.')[0]) !== d.major) fail(`${d.id}: unexpected current Node version`);
      return m[1];
    }
  }
}
export async function refresh({ root = ROOT, ids = [], dryRun = false, io = defaultIO, log = console.log } = {}) {
  const { config, apps } = loadCoverage(root);
  const selected = new Set();
  for (const id of ids) {
    const matches = config.filter(d => id === `${d.app}/${d.id}` || id === d.id);
    if (!matches.length) fail(`unknown dependency: ${id}`);
    if (matches.length > 1) fail(`ambiguous dependency: ${id}; use ${matches.map(d => `${d.app}/${d.id}`).join(' or ')}`);
    selected.add(matches[0]);
  }
  const changed = [], errors = [];
  // Stage each app independently. If one dependency or architecture fails,
  // discard all staged changes for that app; unrelated apps can still update.
  for (const [id, app] of apps) {
    const lines = [...app.lines], messages = [];
    let dirty = false;
    try {
      for (const d of config.filter(d => d.app === id && (!ids.length || selected.has(d)))) {
        const pins = app.blocks.get(`dependency:${d.id}`);
        const next = await resolveDependency(d, app, io);
        if (next.length !== d.sources.length || new Set(next.map(p => p.version)).size !== 1) fail(`${d.id}: inconsistent resolved architectures`);
        for (const [i, s] of d.sources.entries()) {
          const p = pins.find(p => key(p) === key(s)), n = next[i];
          const old = currentVersion(d, p);
          if (compareVersions(n.version, old) < 0) fail(`${d.id}: refusing downgrade ${old} -> ${n.version}`);
          if (p.url === n.url && (!n.sha256 || p.sha256 === n.sha256) && (!n.size || Number(p.size) === n.size)) { messages.push(`${id}/${d.id}/${s.arch}: unchanged (${old})`); continue; }
          // Like update-pins.mjs, use GitHub's published digest and size when
          // both exist. The workflow's apply_extra gate downloads and checks
          // both pins on each architecture before a PR can be opened.
          const actual = d.provider === 'github' && n.sha256 && n.size ? n : await io.download(n.url);
          if (!sha(actual.sha256) || !Number.isSafeInteger(actual.size) || actual.size <= 0 || (n.sha256 && n.sha256 !== actual.sha256) || (n.size && n.size !== actual.size)) fail(`${d.id}/${s.arch}: payload checksum/size mismatch`);
          for (const [k,v] of Object.entries({url:n.url,sha256:actual.sha256,size:actual.size})) {
            const i = p.fields[k]; lines[i] = lines[i].replace(new RegExp(`^(\\s*${k}:\\s*).*$`), (_, prefix) => `${prefix}${v}`);
          }
          dirty = true; messages.push(`${id}/${d.id}/${s.arch}: ${p.url} -> ${n.url}`);
        }
      }
    } catch (e) {
      errors.push(`${id}: ${e.message}`);
      continue;
    }
    if (dirty) {
      if (!dryRun) writeFileSync(app.path, lines.join('\n'));
      changed.push(id);
    }
    for (const message of messages) log(message);
  }
  return { changed, errors };
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2), dryRun = args.includes('--dry-run');
  try {
    const { changed, errors } = await refresh({ ids: args.filter(a => a !== '--dry-run'), dryRun });
    console.log(`${dryRun ? 'would change' : 'changed'} apps: ${changed.join(' ') || '(none)'}`);
    if (errors.length) {
      console.error(`kept existing pins for failed apps:\n${errors.join('\n')}`);
      process.exitCode = 2;
    }
  } catch (e) { console.error(e.message); process.exitCode = 1; }
}
