// Enrich each base apps/<id>.json (from gen-apps-json.sh) with rich metadata
// parsed from the developer repo's Flatpak manifest, AppStream metainfo, and
// flatpark.yml. Best-effort: a missing or malformed source is skipped, never
// fatal, so the build always proceeds.
import { readFileSync, writeFileSync, readdirSync, existsSync, mkdirSync, rmSync, realpathSync } from 'node:fs';
import { execSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { basename, dirname, extname, join, relative, isAbsolute, sep } from 'node:path';
import YAML from 'yaml';
import { XMLParser } from 'fast-xml-parser';
import sharp from 'sharp';
import { requiresOf, installWith } from '../src/lib/requires.mjs';
import { starsRepoOf } from '../src/lib/stars.mjs';
import { languages, normalizeAppstreamLang } from '../src/i18n/config.mjs';
import { sectionFor, sectionsFor } from '../../scripts/lib/catalog-sections.mjs';
import { catalogDetails, upstreamIssuesProblem } from '../../scripts/lib/catalog-details.mjs';
import { issueLookup } from './known-bugs.mjs';
import { baseFs, describePermission, overridePermissions } from '../../scripts/lib/permission-levels.mjs';
import { componentOverrides, MISE_SUGGESTIONS, SDK_LAUNCHER } from '../../scripts/lib/component-overrides.mjs';
import { fetchPublic, publicUrl } from '../../scripts/lib/public-http.mjs';


// How a terminal launcher is used is a property of how the app runs, not what
// it is for, so it is a flag beside the section rather than a section of its
// own: FFmpeg stays in Audio & Video and still says it has no window.
// catalog.interface in flatpark.yml says it outright: `gui` (the default),
// `cli` for a command-line tool, `web` for a local server used through its
// browser page (llama.cpp). The .desktop's Terminal=true is the same for the
// last two, so the descriptor audit makes every terminal launcher pick one.

// Last time we touched this app's package, for the "Recently updated" sort,
// and when it first appeared in the registry, for "Recently added". Git commit
// time of the registry dir is universal (no upstream fetch); `updated` falls
// back from the latest release date to this. Upstream release dates say
// nothing about the listing date, which is why `added` is a separate axis: the
// oldest commit that added a file under the app's dir. Best-effort like
// everything here.
//
// One `git log` over the parent dir (registry/) answers both for every app:
// asking per app walked the whole history twice an app. --no-renames gives
// the same answer as `git log -- <app dir>`, whose rename detection only sees
// paths inside that dir: a file moved in from elsewhere counts as added.
const gitDatesByParent = new Map();
function scanGitDates(dir) {
  const byApp = new Map(); // app dir name -> { updated, added }
  let log;
  try {
    log = execSync('git log --no-renames --relative --format=@%cI --name-status -- .', {
      cwd: dir,
      stdio: ['ignore', 'pipe', 'ignore'],
      maxBuffer: 1 << 28,
    }).toString();
  } catch {
    return byApp;
  }
  let date = '';
  for (const line of log.split('\n')) {
    if (line.startsWith('@')) {
      date = line.slice(1);
      continue;
    }
    const tab = line.indexOf('\t');
    if (tab < 0) continue;
    const top = line.slice(tab + 1).split('/')[0];
    let e = byApp.get(top);
    // git logs newest first: the first commit seen is the last update, the
    // last add seen is the listing.
    if (!e) byApp.set(top, (e = { updated: date, added: '' }));
    if (line[0] === 'A') e.added = date;
  }
  return byApp;
}
function gitDates(srcDir) {
  if (!srcDir || !existsSync(srcDir)) return { updated: '', added: '' };
  const parent = dirname(srcDir);
  if (!gitDatesByParent.has(parent)) gitDatesByParent.set(parent, scanGitDates(parent));
  return gitDatesByParent.get(parent).get(basename(srcDir)) || { updated: '', added: '' };
}

// A shallow checkout reports every app as added by the single grafted commit,
// so gitDates() above hands back one identical timestamp for the whole catalog
// and "Recently added" silently degenerates into registry scan order (i.e.
// alphabetical). That shipped once from delist-prune's (now cleanup.yml) default-depth checkout.
// Any workflow that builds the site needs fetch-depth: 0; refuse to build
// rather than publish a wrong order. FLATPARK_ALLOW_SHALLOW=1 opts out for a
// local shallow clone that does not care about listing dates.
if (process.env.FLATPARK_ALLOW_SHALLOW !== '1') {
  let shallow = '';
  try {
    shallow = execSync('git rev-parse --is-shallow-repository', {
      stdio: ['ignore', 'pipe', 'ignore'],
    })
      .toString()
      .trim();
  } catch {
    shallow = ''; // not a git checkout at all: dates are best-effort, carry on
  }
  if (shallow === 'true') {
    console.error(
      '[enrich] refusing to build from a shallow clone: every app would get the ' +
        'same listing date and the "Recently added" order would be lost. ' +
        'Check out with fetch-depth: 0 (or set FLATPARK_ALLOW_SHALLOW=1).',
    );
    process.exit(1);
  }
}

const dataDir = process.env.FLATPARK_DATA_DIR || 'public';
const appsDir = join(dataDir, 'apps');
const iconsDir = join(dataDir, 'icons');
const shotsDir = join(dataDir, 'screenshots');

// Homepage "Editor's pick" — a site-level curated, ordered id list, decoupled
// from per-app catalog.upstream_approved (the shield) so approvals can
// accumulate without flooding the carousel. Missing file = empty pick, never
// fatal.
const featuredFile = process.env.FLATPARK_FEATURED_FILE || join('..', 'config', 'featured.yml');
const editorPicks = (() => {
  try {
    if (!existsSync(featuredFile)) return [];
    const ids = YAML.parse(readFileSync(featuredFile, 'utf8'))?.featured ?? [];
    return Array.isArray(ids) ? ids.map(String) : [];
  } catch (e) {
    console.warn(`[enrich] featured list parse failed: ${e.message}`);
    return [];
  }
})();

// Install counts from the daily rollup (scripts/catalog/rollup-install-stats.mjs), an
// http(s) URL or a local path. Best-effort like everything here: no stats just
// means no install row and no "Popular" order, never a failed build.
const installStats = await (async () => {
  const src = process.env.FLATPARK_STATS_URL || '';
  if (!src) return null;
  try {
    if (!/^https?:/.test(src)) return JSON.parse(readFileSync(src, 'utf8'));
    const res = await fetch(src, { signal: AbortSignal.timeout(20000) });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return await res.json();
  } catch (e) {
    console.warn(`[enrich] install stats unavailable (${src}): ${e.message}`);
    return null;
  }
})();

// Upstream GitHub stars (src/lib/stars.mjs), the other Popular order. Counted
// daily by the site-stats workflow (site/tools/fetch-stars.mjs) next to the
// install counts, so a publish never waits on the GitHub API: a new listing
// gets its stars the day after. FLATPARK_STARS_URL is that
// JSON, an http(s) URL or a local path
// (FLATPARK_STARS_FILE, the old name, still works). Best-effort like the
// install counts: no file means no star row and no Stars order, never a
// failed build.
const starsByApp = await (async () => {
  const src = process.env.FLATPARK_STARS_URL || process.env.FLATPARK_STARS_FILE || '';
  if (!src || !existsSync(appsDir)) return null;
  let counts;
  try {
    const raw = /^https?:/.test(src)
      ? await (async () => {
          const res = await fetch(src, { signal: AbortSignal.timeout(20000) });
          if (!res.ok) throw new Error(`HTTP ${res.status}`);
          return res.json();
        })()
      : JSON.parse(readFileSync(src, 'utf8'));
    // {"owner/name": {repo, count}} from fetch-stars.mjs; a bare count (a
    // hand-written file for tests or offline builds) is taken as is.
    counts = new Map(
      Object.entries(raw).map(([repo, v]) => [
        repo.toLowerCase(),
        typeof v === 'object' && v ? { repo: v.repo || repo, count: Number(v.count) } : { repo, count: Number(v) },
      ]),
    );
  } catch (e) {
    console.warn(`[enrich] upstream stars unavailable (${src}): ${e.message}`);
    return null;
  }
  const out = {};
  for (const f of readdirSync(appsDir).filter((x) => x.endsWith('.json'))) {
    try {
      const base = JSON.parse(readFileSync(join(appsDir, f), 'utf8'));
      const fyPath = join(base._srcDir || '', 'flatpark.yml');
      const fy = base._srcDir && existsSync(fyPath) ? YAML.parse(readFileSync(fyPath, 'utf8')) : null;
      const repo = starsRepoOf(fy, base.sourceUrl);
      if (!repo) continue;
      const hit = counts.get(repo.toLowerCase());
      if (hit) out[base.id] = hit;
      else console.warn(`[enrich] ${base.id}: no star count for ${repo} (counted daily; new or renamed repo?)`);
    } catch {
      // the per-app pass reports a broken file; here it just has no stars
    }
  }
  return out;
})();

// Shared extensions (build.shared) and the apps that mount them. A shared
// extension has no parent: any app that declares its extension point under
// add-extensions gets it. Its page lists those apps, and theirs link back.
const isSharedDescriptor = (fy) => fy?.build?.shared === true || fy?.build?.shared === 'true';
const sharedLinks = (() => {
  const users = new Map(); // shared extension id -> [{ id, name }]
  const uses = new Map(); // app id -> [{ id, name }]
  if (!existsSync(appsDir)) return { users, uses };
  const shared = new Map();
  const points = [];
  for (const f of readdirSync(appsDir).filter((x) => x.endsWith('.json'))) {
    try {
      const base = JSON.parse(readFileSync(join(appsDir, f), 'utf8'));
      if (isSharedDescriptor(readDescriptor(base._srcDir))) shared.set(base.id, base.name);
      if (base._manifest && existsSync(base._manifest)) {
        const declared = parseManifest(base._manifest)?.['add-extensions'];
        if (declared && typeof declared === 'object') points.push([base.id, base.name, Object.keys(declared)]);
      }
    } catch {
      // the per-app pass reports a broken file
    }
  }
  for (const [id, name, names] of points) {
    for (const ext of names) {
      if (!shared.has(ext) || ext === id) continue;
      users.set(ext, [...(users.get(ext) ?? []), { id, name }]);
      uses.set(id, [...(uses.get(id) ?? []), { id: ext, name: shared.get(ext) }]);
    }
  }
  const byName = (a, b) => a.name.localeCompare(b.name);
  for (const list of users.values()) list.sort(byName);
  return { users, uses };
})();

// Ids seen during enrichment, to flag stale picks (removed/renamed apps).
const enrichedIds = new Set();

// Every cache filename produced this run, so orphans from removed/changed
// screenshots or icons can be pruned once all apps enrich cleanly (keeps R2 lean).
const keptShots = new Set();
const keptIconThumbs = new Set();

// App icons in the registry can be 512px PNGs or multi-hundred-KB SVGs, while
// cards, search rows, collection strips and feeds render them at 32–64 px.
// Emit a 128 px webp (2x Retina for <= 64 px placements) beside each original
// and keep the original untouched for OG cards, JSON-LD, catalog.json and
// larger (>= 80 px) placements. Content-hashed like screenshots so an updated
// icon replaces its thumb cleanly and stale ones are pruned below.
const ICON_THUMB_SIZE = 128;
const ICON_THUMB_RE = new RegExp(`-${ICON_THUMB_SIZE}-[0-9a-f]{10}\\.webp$`);

async function cacheIconThumb(id, iconUrl) {
  if (!iconUrl) return null;
  const srcPath = join(dataDir, iconUrl.replace(/^\/+/, ''));
  if (!existsSync(srcPath)) return null;
  let bytes;
  try {
    bytes = readFileSync(srcPath);
  } catch (e) {
    console.warn(`[enrich] ${id}: icon read failed (${e.message}); using original`);
    return null;
  }
  const h = createHash('sha1').update(bytes).digest('hex').slice(0, 10);
  const stem = basename(iconUrl, extname(iconUrl));
  const name = `${stem}-${ICON_THUMB_SIZE}-${h}.webp`;
  const dest = join(iconsDir, name);
  const localUrl = `/icons/${name}`;
  keptIconThumbs.add(name);
  if (existsSync(dest)) return localUrl;
  try {
    mkdirSync(iconsDir, { recursive: true });
    const meta = await sharp(bytes).metadata();
    const native = Math.max(meta.width ?? ICON_THUMB_SIZE, meta.height ?? ICON_THUMB_SIZE);
    const svg = meta.format === 'svg';
    // Rasterise small-viewBox SVGs straight at ICON_THUMB_SIZE (72 DPI = 1:1)
    // so 24–64 px viewBoxes stay sharp; cap density so malformed tiny viewBoxes
    // cannot blow memory.
    const inputOpts =
      svg && native > 0 && native < ICON_THUMB_SIZE
        ? { density: Math.min(1200, Math.ceil((72 * ICON_THUMB_SIZE) / native)) }
        : {};
    await sharp(bytes, inputOpts)
      .resize(ICON_THUMB_SIZE, ICON_THUMB_SIZE, { fit: 'inside', withoutEnlargement: !svg })
      .webp({ quality: 82, alphaQuality: 90 })
      .toFile(dest);
    return localUrl;
  } catch (e) {
    keptIconThumbs.delete(name);
    console.warn(`[enrich] ${id}: icon thumb failed (${e.message}); using original`);
    return null;
  }
}

// Hotlinked upstream screenshots are slow and frequently time out. Download
// each once, downscale + recompress to webp, and serve locally. The cache
// filename embeds a hash of the upstream URL, so when a metainfo swaps in a
// different screenshot the name changes and we re-pull automatically — a bare
// `${id}-${i}` key silently served the stale shot forever. On any fetch/decode
// failure we keep the original remote URL (best-effort, never fatal).
//
// A screenshot the packager took themselves is committed next to the metainfo
// and linked on main (registryShotPrefix). Read it from the checkout instead:
// the URL 404s until the PR merges, and the file is right here anyway. Its
// bytes go into the cache name, so a replaced file under the same name is
// re-encoded. `registryFile` tells check-links to look for the file, not fetch.
const registryShotPrefix = 'https://raw.githubusercontent.com/flatpark/flatpark/main/registry/';
function registryShot(id, srcDir, url) {
  if (!srcDir || !url.startsWith(`${registryShotPrefix}${id}/`)) return null;
  const rel = url.slice(registryShotPrefix.length);
  const name = rel.slice(id.length + 1);
  const missing = { rel, bytes: null };
  if (name.split('/').some((part) => !part || part === '.' || part === '..')) return missing;
  const file = join(srcDir, name);
  if (!existsSync(file)) return missing;
  const target = realpathSync(file);
  const inside = relative(realpathSync(srcDir), target);
  if (!inside || inside === '..' || inside.startsWith(`..${sep}`) || isAbsolute(inside)) return missing;
  return { rel, bytes: readFileSync(target) };
}

// FLATPARK_ENRICH_SCREENSHOTS=0 leaves every upstream screenshot hotlinked:
// the link check only needs the URLs (it probes each one itself), and
// downloading and re-encoding the whole catalog's screenshots was most of its
// run. Registry screenshots are still marked, so check-links finds the file.
const cacheShots = process.env.FLATPARK_ENRICH_SCREENSHOTS !== '0';

async function cacheScreenshots(id, shots, srcDir) {
  if (!shots.length) return shots;
  if (cacheShots) mkdirSync(shotsDir, { recursive: true });
  const out = [];
  for (let i = 0; i < shots.length; i += 1) {
    let s = shots[i];
    const reg = registryShot(id, srcDir, s.url);
    if (reg) {
      s = { ...s, registryFile: `registry/${reg.rel}`, ...(reg.bytes ? {} : { missing: true }) };
      if (!reg.bytes) {
        console.warn(`[enrich] ${id}: screenshot ${i}: ${s.registryFile} is not in the registry`);
        out.push(s);
        continue;
      }
    }
    if (!cacheShots) { out.push(s); continue; }
    // Discard remote images cached before destination checks were in place.
    const hash = createHash('sha1').update(reg ? s.url : `public-http:${s.url}`);
    if (reg) hash.update(reg.bytes);
    const h = hash.digest('hex').slice(0, 10);
    const name = `${id}-${i}-${h}.webp`;
    const dest = join(shotsDir, name);
    const localUrl = `/screenshots/${name}`;
    try {
      if (!reg) publicUrl(s.url);
      keptShots.add(name);
      if (existsSync(dest)) { out.push({ ...s, url: localUrl }); continue; }
      let bytes = reg?.bytes;
      if (!bytes) {
        const res = await fetchPublic(s.url, { signal: AbortSignal.timeout(20000) });
        if (!res.ok) {
          await res.body?.cancel();
          throw new Error(`HTTP ${res.status}`);
        }
        bytes = Buffer.from(await res.arrayBuffer());
      }
      await sharp(bytes)
        .resize({ width: 1280, withoutEnlargement: true })
        .webp({ quality: 78 })
        .toFile(dest);
      out.push({ ...s, url: localUrl });
    } catch (e) {
      if (e.code === 'ERR_NON_PUBLIC_URL') {
        console.warn(`[enrich] ${id}: screenshot ${i} skipped (${e.message})`);
        continue;
      }
      console.warn(`[enrich] ${id}: screenshot ${i} cache failed (${e.message}); hotlinking`);
      out.push(s);
    }
  }
  return out;
}

const toArray = (x) => (x == null ? [] : Array.isArray(x) ? x : [x]);
const textOf = (x) => (x == null ? '' : typeof x === 'object' ? String(x['#text'] ?? '') : String(x)).trim();

// AppStream carries translations inline: an element tagged with `xml:lang` is a
// translation of its untagged sibling. FlatPark renders app content in the
// source language, so every walk below has to take the untagged element and
// skip the translations. Left unfiltered they do not merely leak, they corrupt:
// translated <p> blocks get concatenated onto the English prose as though they
// were more of it, and a field upstream shipped once per language arrives as an
// array, which textOf renders as the empty string — silently dropping it.
//
// The two parsers put attributes in different places: the ordered walk keeps
// them on the wrapper's ':@' node, the flat one inlines them with the '@_'
// prefix. langOf reads either.
const langOf = (node) =>
  node && typeof node === 'object' ? (node[':@']?.['@_xml:lang'] ?? node['@_xml:lang'] ?? null) : null;
const isSourceLang = (node) => langOf(node) == null;
/** textOf for a field upstream may have shipped once per language. */
const sourceText = (x) => textOf(toArray(x).find(isSourceLang) ?? '');

/**
 * `{ <site locale>: name }` from a component's <name> elements, for each locale
 * whose `appstream` tags (best first) match one of them. A translation equal
 * to the untagged name says nothing and is left out.
 */
function localizedNames(nameNodes, sourceName) {
  const byTag = new Map();
  for (const n of toArray(nameNodes)) {
    const tag = langOf(n);
    const text = textOf(n);
    if (tag != null && text) byTag.set(normalizeAppstreamLang(tag), text);
  }
  const out = {};
  for (const [locale, { appstream = [] }] of Object.entries(languages)) {
    const name = appstream.map((tag) => byTag.get(tag)).find(Boolean);
    if (name && name !== sourceName) out[locale] = name;
  }
  return out;
}

// Search keywords: what upstream says people type to find the app ("word",
// "spreadsheet" for an office suite), from the .desktop's Keywords= and the
// metainfo's <keywords>. Only the search index carries them. The untranslated
// list plus every translation a site locale would pick, since the index is one
// file for all locales and matches every name whatever the page's language.
const siteLangTags = new Set(Object.values(languages).flatMap(({ appstream = [] }) => appstream));
const keepLang = (tag) => tag == null || siteLangTags.has(normalizeAppstreamLang(tag));

/** Keywords= / Keywords[xx]= of a .desktop's [Desktop Entry] group. */
function desktopKeywords(text) {
  const out = [];
  let inEntry = false;
  for (const line of text.split(/\r?\n/)) {
    const group = line.match(/^\[(.+)\]\s*$/);
    if (group) {
      inEntry = group[1] === 'Desktop Entry';
      continue;
    }
    const m = inEntry && line.match(/^Keywords(?:\[([^\]]+)\])?\s*=(.*)$/);
    if (m && keepLang(m[1] ?? null)) out.push(...m[2].split(';'));
  }
  return out;
}

/** The app's keywords, deduplicated case-insensitively, in first-seen order. */
function appKeywords(srcDir, comp) {
  const all = toArray(comp?.keywords).flatMap((k) =>
    keepLang(langOf(k)) ? toArray(k?.keyword ?? k).filter((w) => keepLang(langOf(w))).map(textOf) : [],
  );
  if (srcDir && existsSync(srcDir)) {
    for (const f of readdirSync(srcDir).filter((f) => f.endsWith('.desktop')).sort()) {
      all.push(...desktopKeywords(readFileSync(join(srcDir, f), 'utf8')));
    }
  }
  const seen = new Set();
  return all.map((w) => String(w ?? '').trim()).filter((w) => {
    const key = w.toLowerCase();
    if (!w || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

const xml = new XMLParser({ ignoreAttributes: false, attributeNamePrefix: '@_', trimValues: true });
// A second parser that preserves child order, so an AppStream <description>'s
// <p> and <ul>/<ol> blocks keep the order they appear in the document.
// trimValues stays off so the spaces around inline children (e.g. the text
// before a <code>) survive; orderedText collapses whitespace runs at the end.
// Attributes are kept so the ordered pass can tell one <release> from another
// by version; both walkers below skip the ':@' node they arrive in.
const xmlOrdered = new XMLParser({
  ignoreAttributes: false,
  attributeNamePrefix: '@_',
  preserveOrder: true,
  trimValues: false,
});

// Flatten preserveOrder nodes into a string, recursing into inline children so
// the text inside <code>/<em>/... is kept (e.g. a <li>'s flatpak-override
// command). Collapse whitespace runs introduced by source indentation.
const orderedText = (nodes) =>
  toArray(nodes)
    .map((n) => {
      if (n == null) return '';
      if (typeof n !== 'object') return String(n);
      if ('#text' in n) return String(n['#text'] ?? '');
      // preserveOrder element wrapper, e.g. { code: [ ...children ] } — recurse.
      return Object.keys(n)
        .filter((k) => k !== ':@')
        .map((k) => orderedText(n[k]))
        .join('');
    })
    .join('')
    .replace(/\s+/g, ' ')
    .trim();

// Validate an http(s) URL before turning it into a clickable link run: rejects
// non-http(s) schemes (javascript:, data:, ...) and malformed hosts like
// "https://." or bare placeholder hostnames without a TLD (except localhost/IPs).
function safeHref(raw) {
  const s = String(raw ?? '').trim();
  if (!/^https?:\/\//i.test(s)) return '';
  try {
    const u = new URL(s);
    if (u.protocol !== 'http:' && u.protocol !== 'https:') return '';
    const host = u.hostname;
    if (!host || host.startsWith('.') || host.endsWith('.')) return '';
    const isLocalOrIp =
      host === 'localhost' ||
      /^\d{1,3}(?:\.\d{1,3}){3}$/.test(host) ||
      host.startsWith('[');
    if (!isLocalOrIp && !/\.[a-z0-9-]{2,}$/i.test(host)) return '';
    return s;
  } catch {
    return '';
  }
}

// Split a plain text run into text and clickable link runs for bare http(s)
// URLs, keeping trailing sentence punctuation, CJK/full-width punctuation,
// surrounding quotes, and unbalanced closing brackets outside the link while
// preserving legitimate internal URL characters (e.g. apostrophes, Unicode paths).
const PLAIN_URL_RE =
  /https?:\/\/[^\s<>"`\u2018\u2019\u201C\u201D\u2026\u3000-\u303F\uFF01-\uFF0F\uFF1A-\uFF20\uFF3B-\uFF40\uFF5B-\uFF65]+/gi;
function linkifyText(text) {
  const out = [];
  let lastIdx = 0;
  for (const m of text.matchAll(PLAIN_URL_RE)) {
    const start = m.index ?? 0;
    let url = m[0];
    while (url.length > 0) {
      const ch = url[url.length - 1];
      if (/[.,;:!?']/.test(ch)) {
        url = url.slice(0, -1);
      } else if (
        (ch === ')' && (url.match(/\(/g)?.length ?? 0) < (url.match(/\)/g)?.length ?? 0)) ||
        (ch === ']' && (url.match(/\[/g)?.length ?? 0) < (url.match(/\]/g)?.length ?? 0)) ||
        (ch === '}' && (url.match(/\{/g)?.length ?? 0) < (url.match(/\}/g)?.length ?? 0))
      ) {
        url = url.slice(0, -1);
      } else {
        break;
      }
    }
    const href = safeHref(url);
    if (!href) continue;
    if (start > lastIdx) out.push({ text: text.slice(lastIdx, start) });
    out.push({ text: url, href });
    lastIdx = start + url.length;
  }
  if (lastIdx === 0) return [{ text }];
  if (lastIdx < text.length) out.push({ text: text.slice(lastIdx) });
  return out;
}

// Like orderedText, but keeps inline <code> and <a href="..."> segments as
// distinct runs so the detail page can render commands as code and preserve
// explicit hyperlinks (plus bare http(s) URLs in prose). Returns an array of
// runs, each { text }, { code }, or { text, href }; other inline tags
// (<em>, ...) flatten into the text.
const orderedRuns = (nodes) => {
  const raw = [];
  const pushText = (t) => {
    const prev = raw[raw.length - 1];
    if (prev && 'text' in prev && !('href' in prev)) prev.text += t;
    else raw.push({ text: t });
  };
  const walk = (list) => {
    for (const n of toArray(list)) {
      if (n == null) continue;
      if (typeof n !== 'object') { pushText(String(n)); continue; }
      if ('#text' in n) { pushText(String(n['#text'] ?? '')); continue; }
      for (const k of Object.keys(n)) {
        if (k === ':@') continue;
        if (k === 'code') {
          raw.push({ code: orderedText(n[k]) });
        } else if (k === 'a') {
          const href = safeHref(n[':@']?.['@_href']);
          const label = orderedText(n[k]);
          if (href) raw.push({ text: label || href, href });
          else walk(n[k]);
        } else {
          walk(n[k]);
        }
      }
    }
  };
  walk(nodes);
  // Collapse the whitespace runs source indentation introduces, then trim the
  // outer edges — mirroring orderedText, but per run so inter-run spacing lives.
  for (const r of raw) if ('text' in r && !('href' in r)) r.text = r.text.replace(/\s+/g, ' ');
  if (raw[0] && 'text' in raw[0] && !('href' in raw[0])) raw[0].text = raw[0].text.replace(/^\s+/, '');
  const last = raw[raw.length - 1];
  if (last && 'text' in last && !('href' in last)) last.text = last.text.replace(/\s+$/, '');
  const out = [];
  for (const r of raw) {
    if ('code' in r || 'href' in r) {
      out.push(r);
    } else if (r.text !== '') {
      out.push(...linkifyText(r.text));
    }
  }
  return out;
};

// Turn the children of an AppStream <description> into ordered blocks the
// detail page renders: { type: 'p', runs } for paragraphs and
// { type: 'list', items } (with ordered: true for <ol>) for <ul>/<ol>, where
// each item is itself an array of runs. See orderedRuns for the run shape.
function blocksFrom(descChildren) {
  const blocks = [];
  for (const node of toArray(descChildren)) {
    if (!node || typeof node !== 'object') continue;
    if (!isSourceLang(node)) continue; // a translated <p>/<ul> of a sibling
    if ('p' in node) {
      const runs = orderedRuns(node.p);
      if (runs.length) blocks.push({ type: 'p', runs });
    } else if ('ul' in node || 'ol' in node) {
      const ordered = 'ol' in node;
      const items = toArray(node.ul || node.ol)
        .filter((c) => c && 'li' in c && isSourceLang(c)) // gettext puts translated <li>s inside the source <ul>
        .map((c) => orderedRuns(c.li))
        .filter((runs) => runs.length);
      if (items.length) blocks.push(ordered ? { type: 'list', ordered: true, items } : { type: 'list', items });
    }
  }
  return blocks;
}

const parseOrdered = (rawXml) => {
  try {
    return xmlOrdered.parse(rawXml);
  } catch {
    return null;
  }
};

const componentChildren = (rawXml) => {
  const comp = toArray(parseOrdered(rawXml)).find((n) => n && 'component' in n);
  return comp ? toArray(comp.component) : [];
};

// The component-level <description>, i.e. the About prose. Upstream may tag the
// whole element rather than its paragraphs, so pick the untagged <description>
// rather than the first one — document order does not guarantee English first.
function descriptionBlocks(rawXml) {
  const descNode = componentChildren(rawXml)
    .filter((n) => n && 'description' in n)
    .find(isSourceLang);
  return descNode ? blocksFrom(descNode.description) : [];
}

// Per-release <url type="details"> and <description>, keyed by version. The
// attribute-blind flat parse used for version/date cannot reach either, and
// notes need the ordered walk to keep <p>/<ul> in document order.
function releaseExtras(rawXml) {
  const relsNode = componentChildren(rawXml).find((n) => n && 'releases' in n);
  if (!relsNode) return {};
  const out = {};
  for (const rel of toArray(relsNode.releases)) {
    if (!rel || !('release' in rel)) continue;
    const version = String(rel[':@']?.['@_version'] ?? '').trim();
    if (!version || version in out) continue;
    const kids = toArray(rel.release);
    const urlNode = kids.find((n) => n && 'url' in n);
    const descNode = kids.filter((n) => n && 'description' in n).find(isSourceLang);
    out[version] = {
      url: urlNode ? orderedText(urlNode.url) : '',
      notes: descNode ? blocksFrom(descNode.description) : [],
    };
  }
  return out;
}

function readDescriptor(dir) {
  const path = join(dir || '', 'flatpark.yml');
  return existsSync(path) ? YAML.parse(readFileSync(path, 'utf8')) || {} : null;
}

const lookupIssue = issueLookup();
const overridesByApp = new Map();
// catalog.flathub_overlap entries, published as /flathub-overlap.json for
// stores that show FlatPark and Flathub side by side.
const overlapByApp = new Map();

// The remote FlatPark's install commands name, from the catalog gen-apps-json.sh
// wrote next to the app files.
let catalogRemote;
function remoteName() {
  catalogRemote ??= JSON.parse(readFileSync(join(dataDir, 'catalog.json'), 'utf8')).repo?.remoteName;
  if (!catalogRemote) {
    console.error(`[enrich] ${join(dataDir, 'catalog.json')} names no remote`);
    process.exit(1);
  }
  return catalogRemote;
}

function parentOf(srcDir, id) {
  const dir = join(srcDir, '..', id);
  const fy = readDescriptor(dir);
  const manifest = fy?.build?.manifest ? join(dir, fy.build.manifest) : '';
  if (!manifest || !existsSync(manifest)) {
    console.error(`[enrich] the parent ${id} of ${srcDir} is not in the registry`);
    process.exit(1);
  }
  return { name: fy.name || id, manifest: parseManifest(manifest), descriptor: fy };
}

// policy.dangerous_permissions -> Map(finish-arg without its :ro/:rw mode ->
// reason). An entry still written as a bare string has no reason yet.
function reasonsOf(fy) {
  const out = new Map();
  for (const e of toArray(fy?.policy?.dangerous_permissions)) {
    const reason = typeof e?.reason === 'string' ? e.reason.trim().replace(/\s+/g, ' ') : '';
    if (e?.permission && reason) out.set(baseFs(e.permission), reason);
  }
  return out;
}

function parseManifest(path) {
  const raw = readFileSync(path, 'utf8');
  try {
    return JSON.parse(raw);
  } catch {
    return YAML.parse(raw);
  }
}

function parseLicense(raw) {
  if (!raw) return null;
  // Pull the optional document URL out of a `LicenseRef-<id>=<url>` token. It
  // can stand alone or sit inside a compound SPDX expression (e.g.
  // "MIT AND LicenseRef-proprietary=https://.../LICENSE"); left in the label it
  // is unbreakably long and stretches the app-page layout.
  let url = null;
  const cleaned = raw.replace(/LicenseRef-([^=\s]+)=(\S+)/g, (_, id, u) => {
    url = u;
    return `LicenseRef-${id}`;
  });
  // A bare LicenseRef on its own -> friendly label (drives the Proprietary flag).
  const bare = /^LicenseRef-([^=\s]+)$/.exec(cleaned);
  if (bare) return { label: bare[1] === 'proprietary' ? 'Proprietary' : bare[1], url };
  // Plain or compound SPDX expression: prettify the proprietary ref inline.
  return { label: cleaned.replace(/LicenseRef-proprietary\b/g, 'Proprietary'), url };
}

// Packaging transparency: what the package does around (or to) the vendor's
// build and whether isolation is reduced. A null level marks an isolation
// disclosure. `support-files` is derived from the manifest, the rest are declared
// under `packaging:` in flatpark.yml (scripts/audit-descriptor.mjs fails a
// descriptor whose scripts show a kind it does not declare).
export const PACKAGING_KINDS = {
  'support-files': 'adapted',
  'seeded-config': 'adapted',
  'injected-code': 'modified',
  'file-change': 'modified',
  'runtime-install': 'modified',
  'host-command': null,
  'sandbox-off': null,
};
const PACKAGING_LEVELS = ['modified', 'adapted'];

// The extra-data/archive sources of every module, flattened.
function manifestSources(m) {
  const out = [];
  const walk = (mods) => {
    for (const mod of toArray(mods)) {
      if (!mod || typeof mod !== 'object') continue;
      for (const src of toArray(mod.sources)) if (src && typeof src === 'object' && src.url) out.push(src);
      walk(mod.modules);
    }
  };
  walk(m.modules);
  return out;
}

// Where a download comes from, coarse enough that one project's per-arch
// builds compare equal: host, plus owner/repo on github.com.
function originKey(url) {
  try {
    const u = new URL(url);
    if (u.hostname === 'github.com') return `github.com/${u.pathname.split('/').slice(1, 3).join('/')}`;
    return u.hostname;
  } catch {
    return url;
  }
}

// Components the package adds next to the vendor's build: FlatPark prebuilt
// stacks (appimage-tools only unpacks at install time, so it is not one) and
// extra-data from a different origin than the main payload.
// The main payload is whatever the resolver manages (between the BEGIN/END
// MANAGED EXTRA-DATA markers in the manifest text); without markers, the first
// non-prebuilt extra-data source.
export function supportFiles(m, rawText = '') {
  const names = new Set();
  const srcs = manifestSources(m);
  const prebuilt = /github\.com\/flatpark\/prebuilt\/releases\/download\/([A-Za-z0-9._-]+?)-v\d+\//;
  const managed = /# BEGIN MANAGED EXTRA-DATA([\s\S]*?)# END MANAGED EXTRA-DATA/.exec(rawText);
  const mainOrigins = new Set(
    managed
      ? [...managed[1].matchAll(/url:\s*(\S+)/g)].map((x) => originKey(x[1].replace(/^["']|["']$/g, '')))
      : [srcs.find((s) => s.type === 'extra-data' && !prebuilt.test(s.url))?.url].filter(Boolean).map(originKey),
  );
  for (const s of srcs) {
    const pb = prebuilt.exec(s.url);
    if (pb) {
      if (pb[1] !== 'appimage-tools') names.add(pb[1]);
      continue;
    }
    if (s.type === 'extra-data' && mainOrigins.size && !mainOrigins.has(originKey(s.url))) {
      names.add(String(s.filename || s.url.split('/').pop()).replace(/(\.tar)?\.(gz|xz|zst|bz2|zip|deb|ttc|ttf|tgz|txz)$/, '').replace(/[-_](x86_64|aarch64|amd64|arm64)$/, ''));
    }
  }
  return [...names].sort();
}

// Declared entries + the derived support-files entry -> { level, reducedIsolation, items }.
// `detail` may be a string (English) or a { en, zh-Hans } map.
export function packagingOf(declared, derivedSupport) {
  const items = [];
  for (const e of toArray(declared)) {
    if (!e || typeof e !== 'object' || !Object.hasOwn(PACKAGING_KINDS, e.kind)) {
      console.warn(`[enrich] unknown packaging entry: ${JSON.stringify(e)}`);
      continue;
    }
    const detail = typeof e.detail === 'object' && e.detail ? e.detail : { en: e.detail || '' };
    items.push({ kind: e.kind, level: PACKAGING_KINDS[e.kind], detail });
  }
  if (derivedSupport.length && !items.some((i) => i.kind === 'support-files')) {
    items.push({ kind: 'support-files', level: 'adapted', detail: null, value: derivedSupport.join(', ') });
  }
  const rank = (l) => PACKAGING_LEVELS.indexOf(l);
  // Keep isolation disclosures first, then packaging changes by level.
  items.sort((a, b) => rank(a.level) - rank(b.level));
  const level = items.find((i) => i.level !== null)?.level ?? 'unmodified';
  const reducedIsolation = items.some((i) => i.level === null);
  return { level, reducedIsolation, items };
}

async function enrichOne(file) {
  const path = join(appsDir, file);
  const base = JSON.parse(readFileSync(path, 'utf8'));
  const srcDir = base._srcDir;
  const out = { ...base };
  delete out._srcDir;
  delete out._manifest;
  delete out.catalogDetails;

  // defaults so the page can render unconditionally
  out.developer = '';
  out.license = null;
  out.description = [];
  out.screenshots = [];
  out.releases = [];
  out.urls = {};
  out.categories = out.category ? [out.category] : [];
  out.contentRating = [];
  out.runtime = '';
  out.runtimeVersion = '';
  out.command = '';
  out.proprietary = false;
  out.cli = false;
  out.webUi = false;
  out.maintainer = null;
  out.upstreamIssues = '';
  out.permissions = [];
  let supportDerived = [];
  let packagingDeclared = [];
  let sdkLauncher = false;
  let miseSuggestions = false;
  const envDefaults = new Map();

  // 1. Flatpak manifest -> permissions, runtime, proprietary tag
  try {
    if (base._manifest && existsSync(base._manifest)) {
      const m = parseManifest(base._manifest);
      // An extension has no permissions or runtime of its own: it runs inside
      // its parent with all of the parent's. A page that can't say so must
      // not say "fully sandboxed", so a missing parent stops the build.
      // A shared extension (build.shared) has no parent at all: it runs in
      // each app that declares it, on that app's runtime and with that app's
      // permissions, so its page lists none of its own and names those apps.
      // Its manifest's runtime is the build stand-in, never shown.
      const fy = readDescriptor(srcDir);
      const shared = isSharedDescriptor(fy);
      const parent = fy?.build?.extends && !shared ? parentOf(srcDir, fy.build.extends) : null;
      const host = parent ? parent.manifest : m;
      if (parent) out.parent = { id: fy.build.extends, name: parent.name };
      if (shared) {
        out.shared = true;
        out.consumers = sharedLinks.users.get(base.id) ?? [];
      } else {
        out.runtime = host.runtime || '';
        out.runtimeVersion = host['runtime-version'] ? String(host['runtime-version']) : '';
        // The reason declared in policy.dangerous_permissions, shown next to
        // the permission. An extension shows its parent's permissions, so
        // their reasons come from the parent's descriptor.
        const reasons = reasonsOf(parent ? parent.descriptor : fy);
        // The package's own --env values: restoring an override's variable
        // means setting it back to this, not unsetting it.
        for (const arg of toArray(host['finish-args'])) {
          const m = /^--env=([A-Za-z_][A-Za-z0-9_]*)=(.*)$/.exec(String(arg));
          if (m) envDefaults.set(m[1], m[2]);
        }
        out.permissions = toArray(host['finish-args']).map((arg) => {
          const p = describePermission(arg);
          const reason = p && reasons.get(baseFs(arg));
          return p && reason ? { ...p, reason } : p;
        }).filter(Boolean);
      }
      out.command = m.command || '';
      // The shared extensions this app mounts.
      const uses = sharedLinks.uses.get(base.id) ?? [];
      if (uses.length) out.uses = uses;
      const manifestText = readFileSync(base._manifest, 'utf8');
      supportDerived = supportFiles(m, manifestText);
      sdkLauncher = manifestText.includes(SDK_LAUNCHER);
      miseSuggestions = manifestText.includes(MISE_SUGGESTIONS);
      if (toArray(m.tags).includes('proprietary')) out.proprietary = true;
    }
  } catch (e) {
    console.warn(`[enrich] ${base.id}: manifest parse failed: ${e.message}`);
  }

  // 2. AppStream metainfo -> description, screenshots, releases, developer, license, urls
  let metainfo = null;
  try {
    const candidates = [
      join(srcDir || '', `${base.id}.metainfo.xml`),
      join(srcDir || '', `${base.id}.appdata.xml`),
    ];
    const metainfoPath = candidates.find((p) => p && existsSync(p));
    if (metainfoPath) {
      const rawXml = readFileSync(metainfoPath, 'utf8');
      const comp = xml.parse(rawXml).component || {};
      metainfo = comp;
      out.description = descriptionBlocks(rawXml);
      out.screenshots = toArray(comp.screenshots?.screenshot).map((s) => {
        const imgs = toArray(s.image);
        const img = imgs.find((i) => (typeof i === 'object' ? i['@_type'] : 'source') === 'source') || imgs[0];
        return { url: textOf(img), caption: sourceText(s.caption) };
      }).filter((s) => s.url);
      // Notes are upstream's own words when they bothered to supply them; `url`
      // links out to their release page. Either, both or neither may be there.
      const extras = releaseExtras(rawXml);
      out.releases = toArray(comp.releases?.release).map((r) => {
        const version = String(r['@_version'] ?? '');
        const extra = extras[version] || {};
        return {
          version,
          date: String(r['@_date'] ?? ''),
          url: extra.url || '',
          notes: extra.notes || [],
        };
      }).filter((r) => r.version);
      out.developer = sourceText(comp.developer?.name) || sourceText(comp.developer_name) || '';
      // Translated names upstream ships, keyed by site locale: a reader of
      // the Chinese site knows 企业微信, not WeCom. Pages show the one for
      // their locale; titles and the search index carry them next to the
      // untagged name. Which xml:lang tags count for which locale is in
      // i18n/config.mjs.
      const names = localizedNames(comp.name, base.name);
      if (Object.keys(names).length) out.names = names;
      const lic = parseLicense(textOf(comp.project_license));
      if (lic) out.license = lic;
      for (const u of toArray(comp.url)) {
        const type = typeof u === 'object' ? u['@_type'] : 'homepage';
        if (type) out.urls[type] = textOf(u);
      }
      const cats = toArray(comp.categories?.category).map(textOf).filter(Boolean);
      if (cats.length) out.categories = cats;
      out.contentRating = toArray(comp.content_rating?.content_attribute).map((a) => ({
        id: typeof a === 'object' ? a['@_id'] : '',
        value: textOf(a),
      })).filter((a) => a.id);
    }
  } catch (e) {
    console.warn(`[enrich] ${base.id}: metainfo parse failed: ${e.message}`);
  }
  const keywords = appKeywords(srcDir, metainfo);
  if (keywords.length) out.keywords = keywords;

  // 3. flatpark.yml -> maintainer, website, policy and catalog details
  try {
    const fy = readDescriptor(srcDir);
    if (fy) {
      if (fy.maintainer) out.maintainer = fy.maintainer;
      if (fy.website) out.website = fy.website;
      // Developer identity (docs/packagers/basics.md): person/organization
      // group by GitHub username, company by its site's host (www stripped).
      // `href` is the external link the app page offers: the url when set,
      // otherwise the GitHub profile.
      const dev = fy.developer;
      if (dev && typeof dev === 'object' && !Array.isArray(dev) && dev.type) {
        const type = String(dev.type);
        const github = dev.github ? String(dev.github) : '';
        const url = dev.url ? String(dev.url) : '';
        const name = dev.name ? String(dev.name).trim() : '';
        let host = '';
        if (url) {
          try { host = new URL(url).hostname.toLowerCase().replace(/^www\./, ''); } catch { /* audit reports */ }
        }
        const slug = (type === 'company' ? host : github.toLowerCase()).replace(/[^a-z0-9._-]+/g, '-');
        if (slug) {
          const key = type === 'company' ? `url:${slug}` : `github:${slug}`;
          const href = url || (github ? `https://github.com/${github}` : '');
          out.developerInfo = { type, github, url, name, key, slug, href };
          if (name) out.developer = name;
          else if (!out.developer) out.developer = github || slug;
        }
      }
      if (fy.policy?.proprietary) out.proprietary = true;
      if (fy.build?.mode) out.buildMode = fy.build.mode;
      if (fy.catalog?.source_public === true) out.sourcePublic = true;
      out.upstreamApproved = !!fy.catalog?.upstream_approved; // upstream developer consented to this listing
      // Upstream's own tracker, for the app page's "Upstream issues" row
      // (scripts/lib/catalog-details.mjs); the metainfo bugtracker stays
      // FlatPark's prefilled form.
      if (typeof fy.catalog?.upstream_issues === 'string') {
        const upstreamIssues = fy.catalog.upstream_issues.trim();
        const problem = upstreamIssues && upstreamIssuesProblem(upstreamIssues);
        if (problem) console.warn(`[enrich] ${base.id}: catalog.upstream_issues ${upstreamIssues}: ${problem}`);
        else if (upstreamIssues) out.upstreamIssues = upstreamIssues;
      }
      out.cli = fy.catalog?.interface === 'cli';
      out.webUi = fy.catalog?.interface === 'web';
      packagingDeclared = fy.packaging;
      out.requires = requiresOf(fy);
      const { known_bugs, ...details } = catalogDetails(fy.catalog);
      if (known_bugs) {
        const bugs = (await Promise.all(known_bugs.map(lookupIssue))).filter(Boolean);
        if (bugs.length) details.known_bugs = bugs;
      }
      // The package's own entries, then those its shared components bring
      // (component-overrides.mjs), which no metainfo has to repeat.
      const overrides = [
        ...(details.optional_overrides ?? []),
        ...componentOverrides({ uses: out.uses, sdkLauncher, miseSuggestions, runtimeVersion: out.runtimeVersion }),
      ];
      if (overrides.length) {
        details.optional_overrides = overrides.map((override) => {
          const args = override.args ?? [];
          const restore = Object.fromEntries(args
            .map((arg) => /^--env=([A-Za-z_][A-Za-z0-9_]*)=/.exec(arg)?.[1])
            .filter((name) => name && envDefaults.has(name))
            .map((name) => [name, envDefaults.get(name)]));
          return {
            ...override,
            args,
            ...(Object.keys(restore).length ? { restore_env: restore } : {}),
            permissions: overridePermissions(args),
          };
        });
      }
      if (Object.keys(details).length) out.catalogDetails = details;
    }
  } catch (e) {
    console.warn(`[enrich] ${base.id}: flatpark.yml parse failed: ${e.message}`);
  }

  out.packaging = packagingOf(packagingDeclared, supportDerived);
  out.requires = out.requires || [];
  if (out.parent && !out.requires.some((r) => r.ref === out.parent.id)) {
    out.requires.push({ remote: remoteName(), ref: out.parent.id, name: out.parent.name });
  }
  out.installCmd = installWith(base.installCmd, [out]);

  const iconThumb = await cacheIconThumb(out.id, out.icon);
  if (iconThumb) out.iconThumb = iconThumb;

  out.screenshots = await cacheScreenshots(out.id, out.screenshots, srcDir);

  if (!out.website) out.website = out.urls.homepage || '';
  if (out.license?.label === 'Proprietary') out.proprietary = true;

  // Catalog facets for sort + filter (homepage / browse page). An extension
  // is not an app of its own: it files under the `extensions` section, which
  // the lists leave out unless it is asked for, and its parent's page lists it.
  out.section = out.parent || out.shared ? 'extensions' : sectionFor(out.category);
  // Every section the app is listed in: its own, then those its
  // subcategories belong to (docs/packagers/categories.md).
  out.subcategories = out.section === 'extensions' ? [] : out.subcategories || [];
  out.sections = out.section === 'extensions' ? ['extensions'] : sectionsFor(out.category, out.subcategories);
  out.upstreamApproved = out.upstreamApproved || false;
  // Editor's pick and the shield are independent axes: a pick needs no
  // approval, an approval earns no pick.
  const pickRank = editorPicks.indexOf(out.id);
  out.featured = pickRank >= 0;
  out.featuredRank = out.featured ? pickRank : null;
  enrichedIds.add(out.id);
  // Prefer upstream release date; fall back to registry commit time.
  const git = gitDates(srcDir);
  out.updated = out.releases?.[0]?.date || git.updated || '';
  // Listing date — when we added the app, never an upstream date.
  out.added = git.added;
  // Only new installs in the last 30 days are shown, and Popular sorts by
  // them: updates count the same people again every release (rewarding apps
  // that ship daily), and all-time figures only reach back to when counting
  // started (2026-10-04), which shortchanges apps listed before it. totals.json
  // keeps downloads/active for maintainers.
  // An app with no row yet (listed after the last rollup) counts as zero —
  // but only once anything has been counted at all (`since` set). Before the
  // first counted day, totals.json exists but is empty, and a "0" on every
  // page would read as "nobody uses this", not "not measured yet".
  if (installStats?.since && installStats.apps) {
    const s = installStats.apps[out.id];
    out.stats = {
      installs30: s?.installs30 ?? 0,
      since: installStats.since,
    };
  }
  // No row means "not measured" (no repository, or the lookup did not run),
  // which the Stars order sorts after every counted app rather than as 0.
  const stars = starsByApp?.[out.id];
  if (stars) out.upstreamStars = stars;

  writeFileSync(path, JSON.stringify(out, null, 2) + '\n');
  if (out.catalogDetails?.optional_overrides) {
    overridesByApp.set(out.id, out.catalogDetails.optional_overrides);
  }
  const overlap = out.catalogDetails?.flathub_overlap;
  if (overlap) {
    overlapByApp.set(out.id, {
      id: out.id,
      flathub_id: overlap.flathub_id ?? out.id,
      reason: overlap.reason.en,
      dedupe_recommend: overlap.dedupe_recommend,
    });
  }
  return out.id;
}

if (!existsSync(appsDir)) {
  console.warn(`[enrich] no apps dir at ${appsDir}; nothing to enrich`);
  process.exit(0);
}
const files = readdirSync(appsDir).filter((f) => f.endsWith('.json'));
// A few apps at a time: most of an app's time is waiting on a screenshot
// download (up to 20 s when upstream is slow) or on sharp, neither of which
// needs the others to wait.
const CONCURRENCY = Number(process.env.FLATPARK_ENRICH_JOBS) || 8;
let n = 0;
let next = 0;
await Promise.all(
  Array.from({ length: Math.min(CONCURRENCY, files.length) }, async () => {
    while (next < files.length) {
      const f = files[next++];
      try {
        await enrichOne(f);
        n += 1;
      } catch (e) {
        console.warn(`[enrich] ${f}: ${e.message}`);
      }
    }
  }),
);
console.log(`[enrich] enriched ${n}/${files.length} app file(s) in ${appsDir}`);
// Per-app JSON is stripped from the published site. Expose the structured
// override entries on the public catalog for clients such as Parkland.
const catalogPath = join(dataDir, 'catalog.json');
if (existsSync(catalogPath)) {
  const catalog = JSON.parse(readFileSync(catalogPath, 'utf8'));
  for (const app of catalog.apps) {
    delete app.optional_overrides;
    const overrides = overridesByApp.get(app.id);
    if (overrides) app.optional_overrides = overrides;
  }
  writeFileSync(catalogPath, JSON.stringify(catalog, null, 2) + '\n');
  // Only apps still in the catalog; sorted so the file diffs cleanly.
  const listed = new Set(catalog.apps.map((app) => app.id));
  const overlap = [...overlapByApp.values()]
    .filter((entry) => listed.has(entry.id))
    .sort((a, b) => a.id.localeCompare(b.id));
  writeFileSync(join(dataDir, 'flathub-overlap.json'), JSON.stringify(overlap, null, 2) + '\n');
}
for (const id of editorPicks) {
  if (!enrichedIds.has(id)) console.warn(`[enrich] featured list names unknown app ${id}`);
}

// Drop cached webps no longer referenced by any app (renamed after an upstream
// screenshot swap or icon edit, or a removed app). Only when every app enriched
// cleanly — a skipped app keeps its old JSON pointing at its old files, so
// pruning them would break its detail page.
if (cacheShots && n === files.length && existsSync(shotsDir)) {
  let pruned = 0;
  for (const f of readdirSync(shotsDir)) {
    if (f.endsWith('.webp') && !keptShots.has(f)) {
      rmSync(join(shotsDir, f));
      pruned += 1;
    }
  }
  if (pruned) console.log(`[enrich] pruned ${pruned} orphaned screenshot(s)`);
}
if (n === files.length && existsSync(iconsDir)) {
  let pruned = 0;
  for (const f of readdirSync(iconsDir)) {
    if (ICON_THUMB_RE.test(f) && !keptIconThumbs.has(f)) {
      rmSync(join(iconsDir, f));
      pruned += 1;
    }
  }
  if (pruned) console.log(`[enrich] pruned ${pruned} orphaned icon thumbnail(s)`);
}
