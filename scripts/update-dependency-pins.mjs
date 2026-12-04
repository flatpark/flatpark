#!/usr/bin/env node
// Refresh only explicitly managed third-party extra-data, independently of
// app version. No AppStream changes. Usage: [--dry-run] [app-id/dependency-id ...].
// An unqualified dependency ID is accepted when unique in the registry.
import { writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { get as httpsGet } from 'node:https';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ROOT, key, loadCoverage } from './check-dependency-coverage.mjs';

const GH = 'https://api.github.com';
const ANDROID = 'https://dl.google.com/android/repository/';
const platformToolsName = /^platform-tools_r(\d+\.\d+\.\d+)-linux\.zip$/;
const fail = (m) => { throw new Error(m); };
const sha = (s) => /^[0-9a-f]{64}$/.test(s || '');
const numeric = (v) => /^\d+(?:\.\d+)*$/.test(v || '');
// An optional "series" ("2.2") keeps a pin on that line, for a dependency whose
// next minor the app has not been checked against.
const inSeries = (v, series) => series === undefined || v === series || v.startsWith(`${series}.`);
export function compareVersions(a, b) {
  if (!numeric(a) || !numeric(b)) fail(`unsupported stable version: ${a}, ${b}`);
  const x = a.split('.').map(Number), y = b.split('.').map(Number);
  for (let i = 0; i < Math.max(x.length, y.length); i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
  return 0;
}
const unique = (list, label) => { if (list.length !== 1) fail(`${label}: expected one match, got ${list.length}`); return list[0]; };
const basename = (url) => new URL(url).pathname.split('/').pop();
// A URL from a policy, release response or Location header is not a trusted
// request destination. Select a fixed HTTPS origin and validate the resource
// path for the specific provider before opening a connection.
function httpsURL(url) {
  if (typeof url !== 'string' || !url.startsWith('https://') || /[\s\\\x00-\x1f\x7f]/.test(url)) fail('invalid HTTPS URL');
  const u = new URL(url);
  if (u.protocol !== 'https:' || u.port || u.username || u.password || u.hash || url !== u.href) fail('invalid HTTPS URL');
  return u;
}
function urlOn(url, host) {
  const u = httpsURL(url);
  if (u.hostname !== host || u.search) fail('unexpected download URL');
  return url;
}
function target(url, kind, redirected = false) {
  const u = httpsURL(url), p = u.pathname;
  let origin;
  // Only release downloads may redirect, once, to GitHub's asset CDN. The
  // signed query string is needed there; it is never logged or stored as a pin.
  if (redirected) {
    if (!/^\/github-production-release-asset(?:-[a-f0-9]+)?\/[A-Za-z0-9_./-]+$/.test(p)) fail('unexpected release asset redirect path');
    switch (u.hostname) {
      case 'release-assets.githubusercontent.com': origin = 'https://release-assets.githubusercontent.com'; break;
      case 'objects.githubusercontent.com': origin = 'https://objects.githubusercontent.com'; break;
      default: fail('unapproved release asset redirect host');
    }
  } else {
    if (u.search) fail('unexpected query in upstream URL');
    switch (u.hostname) {
      case 'api.github.com':
        if (kind !== 'json' || !/^\/repos\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/releases\/latest$/.test(p)) fail('unexpected GitHub API path');
        origin = 'https://api.github.com'; break;
      case 'pypi.org':
        if (kind !== 'json' || !/^\/pypi\/[A-Za-z0-9_.-]+\/json$/.test(p)) fail('unexpected PyPI API path');
        origin = 'https://pypi.org'; break;
      case 'nodejs.org':
        if (!(kind === 'json' && p === '/dist/index.json') &&
            !(kind === 'text' && /^\/dist\/v\d+(?:\.\d+)+\/SHASUMS256\.txt$/.test(p)) &&
            !(kind === 'download' && /^\/dist\/v(\d+(?:\.\d+)+)\/node-v\1-linux-(?:x64|arm64)\.tar\.xz$/.test(p))) fail('unexpected Node.js path');
        origin = 'https://nodejs.org'; break;
      case 'dl.google.com':
        if (!(kind === 'text' && p === '/android/repository/repository2-3.xml') &&
            !(kind === 'download' && p.startsWith('/android/repository/') && platformToolsName.test(p.slice('/android/repository/'.length)))) fail('unexpected Android repository path');
        origin = 'https://dl.google.com'; break;
      case 'github.com':
        if (kind !== 'download' || (!/^\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+\/releases\/download\/v?\d+(?:\.\d+)*\/[A-Za-z0-9_.-]+$/.test(p) &&
            !/^\/ArtifexSoftware\/ghostpdl-downloads\/releases\/download\/gs\d+\/gs_\d+\.\d{2}\.\d+_amd64_snap\.tgz$/.test(p))) fail('unexpected GitHub release path');
        origin = 'https://github.com'; break;
      case 'files.pythonhosted.org':
        if (kind !== 'download' || !/^\/packages\/[a-f0-9]{2}\/[a-f0-9]{2}\/[a-f0-9]{60}\/[A-Za-z0-9_.-]+\.whl$/.test(p)) fail('unexpected PyPI wheel path');
        origin = 'https://files.pythonhosted.org'; break;
      default: fail('unapproved upstream host');
    }
  }
  return { origin, path: p + u.search };
}
function openHTTPS(origin, options) {
  return new Promise((resolve, reject) => {
    // The origin is a literal selected above; the separately validated path
    // cannot change the hostname, protocol, port or request headers.
    const req = httpsGet(origin, options, resolve);
    req.once('error', reject);
  });
}
export function createIO(open = openHTTPS, token = process.env.GITHUB_TOKEN) {
  async function request(url, kind) {
    let next = target(url, kind);
    const signal = AbortSignal.timeout(180_000);
    for (let hop = 0; ; hop++) {
      const { origin, path } = next;
      const headers = { 'user-agent': 'FlatPark dependency-pins' };
      if (origin === 'https://api.github.com') {
        headers.accept = 'application/vnd.github+json';
        if (token) headers.authorization = `Bearer ${token}`;
      }
      const r = await open(origin, { path, headers, signal });
      if ([301, 302, 303, 307, 308].includes(r.statusCode)) {
        const location = r.headers.location;
        r.destroy();
        if (hop || origin !== 'https://github.com' || kind !== 'download' || typeof location !== 'string') fail('unexpected upstream redirect');
        next = target(location, kind, true);
        continue;
      }
      if (r.statusCode < 200 || r.statusCode >= 300) {
        r.destroy(); fail(`HTTP ${r.statusCode}: ${origin}`);
      }
      return r;
    }
  }
  async function text(url, kind) {
    const r = await request(url, kind), chunks = [];
    for await (const chunk of r) chunks.push(chunk);
    return Buffer.concat(chunks).toString('utf8');
  }
  return {
    json: async (url) => JSON.parse(await text(url, 'json')),
    text: async (url) => text(url, 'text'),
    download: async (url) => {
      const r = await request(url, 'download'), h = createHash('sha256'); let size = 0;
      for await (const chunk of r) { h.update(chunk); size += chunk.length; }
      return { sha256: h.digest('hex'), size };
    },
  };
}
export const defaultIO = createIO();
function releaseVersion(tag) {
  const v = String(tag || '').replace(/^v/, '');
  if (!numeric(v)) fail(`not a numeric stable tag: ${tag}`);
  return v;
}
// Ghostscript tags omit the dots (gs10080), but the snap name carries
// the unambiguous version (10.08.0). Validate both together.
function githubVersion(d, tag, name) {
  if (d.tagFormat !== 'ghostscript') return releaseVersion(tag);
  const m = /^gs_(\d+\.\d{2}\.\d+)_amd64_snap\.tgz$/.exec(name);
  if (!m || tag !== `gs${m[1].replaceAll('.', '')}`) fail(`${d.id}: mismatched Ghostscript tag/asset`);
  return m[1];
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
  target(url, 'download');
  if (digest != null && !sha(digest)) fail(`invalid upstream SHA256: ${url}`);
  if (size != null && (!Number.isSafeInteger(size) || size <= 0)) fail(`invalid upstream size: ${url}`);
  return { url, version, sha256: digest, size };
}
async function github(d, io) {
  const [owner, repo] = d.repo.split('/').map(encodeURIComponent);
  const rel = await io.json(`${GH}/repos/${owner}/${repo}/releases/latest`);
  if (rel.draft !== false || rel.prerelease !== false) fail(`${d.id}: unexpected release`);
  const v = d.tagFormat === 'ghostscript'
    ? githubVersion(d, rel.tag_name, unique((rel.assets || []).filter(a => /^gs_\d+\.\d{2}\.\d+_amd64_snap\.tgz$/.test(a.name)), `${d.id} snap`).name)
    : releaseVersion(rel.tag_name);
  return d.sources.map(s => {
    const name = s.asset.replaceAll('{version}', v);
    const a = unique((rel.assets || []).filter(a => a.name === name), `${d.id}/${s.arch} ${name}`);
    if (ghTag(a.browser_download_url, d.repo) !== rel.tag_name || basename(a.browser_download_url) !== name) fail(`${d.id}: mismatched asset URL`);
    const digest = a.digest == null ? undefined : String(a.digest).replace(/^sha256:/, '');
    return candidate(a.browser_download_url, v, digest, a.size);
  });
}
async function pypi(d, io) {
  const data = await io.json(`https://pypi.org/pypi/${encodeURIComponent(d.project)}/json`);
  // Project's latest release can drop this Python ABI. Select newest stable,
  // non-yanked compatible wheel, not simply info.version.
  for (const v of Object.keys(data.releases || {}).filter(v => numeric(v) && inSeries(v, d.series)).sort((a,b) => compareVersions(b,a))) {
    const name = `${d.project}-${v}${d.wheelSuffix}`;
    const files = data.releases[v].filter(f => f.filename === name && f.packagetype === 'bdist_wheel' && f.yanked === false);
    if (!files.length) continue;
    const f = unique(files, name);
    if (basename(urlOn(f.url, 'files.pythonhosted.org')) !== name || !sha(f.digests?.sha256)) fail(`${name}: unexpected wheel metadata`);
    return [candidate(f.url, v, f.digests.sha256, f.size)];
  }
  fail(`${d.id}: no compatible stable wheel${d.series ? ` in series ${d.series}` : ''}`);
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
async function androidPlatformTools(d, io) {
  // Match the standalone AndroidPlatformTools resolver: stable channel,
  // no previews, versioned Linux archive. Python is already in the CI image.
  const xml = await io.text(`${ANDROID}repository2-3.xml`);
  const releases = JSON.parse(execFileSync('python3', ['-c', `
import json, sys, xml.etree.ElementTree as ET
releases = []
for package in ET.parse(sys.stdin).getroot().findall('remotePackage'):
    channel = package.find('channelRef')
    if package.get('path') != 'platform-tools' or channel is None or channel.get('ref') != 'channel-0':
        continue
    revision = package.find('revision')
    if revision.find('preview') is not None:
        continue
    version = '.'.join(str(int(revision.findtext(part, '0'))) for part in ('major', 'minor', 'micro'))
    for archive in package.findall('archives/archive'):
        if archive.findtext('host-os') != 'linux':
            continue
        complete = archive.find('complete')
        releases.append({'version': version, 'name': complete.findtext('url'), 'size': int(complete.findtext('size'))})
print(json.dumps(releases))
`], { input: xml, encoding: 'utf8' }));
  if (!releases.length) fail(`${d.id}: no stable Linux platform-tools release`);
  for (const r of releases) if (r.name !== `platform-tools_r${r.version}-linux.zip`) fail(`${d.id}: unexpected Linux platform-tools URL`);
  releases.sort((a,b) => compareVersions(b.version,a.version));
  const r = unique(releases.filter(r => r.version === releases[0].version), `${d.id} Linux archive`);
  return [candidate(`${ANDROID}${r.name}`, r.version, undefined, r.size)];
}
export async function resolveDependency(d, app, io = defaultIO) {
  switch (d.provider) {
    case 'github': return github(d, io);
    case 'pypi': return pypi(d, io);
    case 'node': return node(d, io);
    case 'android-platform-tools': return androidPlatformTools(d, io);
    default: fail(`unknown provider: ${d.provider}`);
  }
}
function currentVersion(d, p) {
  switch (d.provider) {
    case 'github': return githubVersion(d, ghTag(p.url, d.repo), basename(p.url));
    case 'android-platform-tools': {
      target(p.url, 'download');
      const m = p.url.startsWith(ANDROID) && platformToolsName.exec(basename(p.url));
      if (!m) fail(`${d.id}: unexpected current platform-tools URL`);
      return m[1];
    }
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
