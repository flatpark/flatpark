#!/usr/bin/env node
// Daily sweep of every listed app's upstream issue tracker for reports that
// mention Flatpak or FlatPark. Users of a FlatPark package often report a
// sandbox bug to the app's developer, not to us: DBX's flicker (our wrapper's
// WEBKIT_DISABLE_DMABUF_RENDERER=1) sat in t8y2/dbx for eight weeks before
// anyone filed it here. This finds those reports the day they are written.
//
//   upstream-watch.mjs [--hours 24 | --since <ISO time>] [--app <id>]...
//                      [--registry <dir>] [--rev <git rev>] [--json <file>]
//
// Prints a markdown digest on stdout; --json also writes {since, count, hits}.
// --rev reads the registry at a git revision (to check a de-listed app).
//
// Trackers: GitHub (batched search), GitLab and Gitea/Forgejo/Codeberg (per
// repo). A source_url that is not a forge repo (closed-source download pages)
// is not watched and is counted in the digest.
//
// Each hit is re-read and only text written inside the window counts:
//   strong     someone names FlatPark
//   likely     a user says Flatpak, and upstream ships no Flatpak of its own
//   ambiguous  a user says Flatpak, and upstream ships one too (upstream.manifest
//              in the descriptor, or a .flatpak among its recent release assets),
//              so it may be theirs
// Dropped: issues a FlatPark maintainer opened (our "now on FlatPark" heads-ups:
// replies there are followed in that thread and in #379, not here), text by
// FlatPark maintainers elsewhere, [bot] accounts,
// upstream maintainers talking about their own Flatpak, Flathub reports, and
// reports whose Flatpak line names another app id ("Flatpak (com.brave.Browser)"
// under com.brave.Origin): that is upstream's or Flathub's package, not ours.
//
// The digest goes into a public issue, so it must not ping or backlink
// upstream: GitHub links go through redirect.github.com (what Dependabot does
// to avoid "mentioned this issue" events), and @mentions and #refs in quoted
// text are defused.
import { readFileSync, readdirSync, existsSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

// FlatPark maintainers: they post the "now on FlatPark" notices upstream.
export const IGNORE_AUTHORS = new Set(['jing2uo']);
const MAINTAINER = new Set(['OWNER', 'MEMBER', 'COLLABORATOR']);
const FLATPARK_RE = /flatpark/i;
const FLATPAK_RE = /flatpak/i;
const FLATHUB_RE = /flathub/i;
// A reverse-DNS app id; platform D-Bus names are not someone else's package.
const APP_ID_RE = /\b(?:com|org|io|net|dev|me|app|ai|im|rocks|press|tv|eu|de|fr|xyz|page|studio)\.[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)+/g;
const PLATFORM_ID_RE = /^org\.(?:freedesktop|gnome|kde|mpris|gtk)\./i;
const GITHUB_BATCH = 20;
const SEARCH_GAP_MS = 2200; // search API: 30 requests a minute

// ---- registry

export function readDescriptor(text) {
  const m = (re) => (text.match(re) || [])[1] || '';
  const up = text.match(/^upstream:\n((?:[ \t#].*\n|\n)*)/m);
  return {
    id: m(/^id:\s*(\S+)/m),
    source: m(/^source_url:\s*(\S+)/m),
    upstreamFlatpak: !!(up && /^\s+manifest:/m.test(up[1])),
  };
}

function loadRegistry(root, rev, only) {
  let files, read;
  if (rev) {
    const git = (...a) => execFileSync('git', ['-C', root, ...a], { encoding: 'utf8', maxBuffer: 1 << 26 });
    files = git('ls-tree', '-r', '--name-only', rev, 'registry/').split('\n').filter((f) => f.endsWith('/flatpark.yml'));
    read = (f) => git('show', `${rev}:${f}`);
  } else {
    files = readdirSync(join(root, 'registry'))
      .map((d) => `registry/${d}/flatpark.yml`)
      .filter((f) => existsSync(join(root, f)));
    read = (f) => readFileSync(join(root, f), 'utf8');
  }
  return files.map((f) => readDescriptor(read(f))).filter((a) => a.id && (!only.size || only.has(a.id)));
}

export function forgeOf(url) {
  let u;
  try { u = new URL(url); } catch { return null; }
  const parts = u.pathname.split('/').filter(Boolean);
  if (parts.length < 2 || u.host === 'sourceforge.net') return null;
  const repo = `${parts[0]}/${parts[1].replace(/\.git$/, '')}`;
  if (u.host === 'github.com') return { kind: 'github', host: u.host, repo };
  if (u.host.includes('gitlab')) return { kind: 'gitlab', host: u.host, repo };
  return { kind: 'gitea', host: u.host, repo }; // probed; skipped if it is not one
}

// ---- HTTP

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function getJson(url, headers = {}) {
  for (let attempt = 0; ; attempt++) {
    const res = await fetch(url, { headers: { accept: 'application/json', 'user-agent': 'flatpark-upstream-watch', ...headers } });
    if ((res.status === 403 || res.status === 429) && attempt < 3) {
      const reset = Number(res.headers.get('x-ratelimit-reset')) * 1000;
      await sleep(Math.min(Math.max(reset - Date.now(), 5000), 70000));
      continue;
    }
    if (!res.ok) throw new Error(`${res.status} ${url}`);
    return { body: await res.json(), link: res.headers.get('link') || '' };
  }
}

const ghHeaders = () => {
  const t = process.env.GH_TOKEN || process.env.GITHUB_TOKEN;
  return t ? { authorization: `Bearer ${t}`, 'x-github-api-version': '2022-11-28' } : {};
};

async function ghAll(url) {
  const out = [];
  while (url) {
    const { body, link } = await getJson(url, ghHeaders());
    out.push(...body);
    url = (link.match(/<([^>]+)>;\s*rel="next"/) || [])[1];
  }
  return out;
}

// ---- collectors: each hit is {app, url, title, created, state, texts: [{author, at, text, assoc}]}

async function* github(appsByRepo, since) {
  const repos = [...appsByRepo.keys()].sort();
  for (let i = 0; i < repos.length; i += GITHUB_BATCH) {
    const q = repos.slice(i, i + GITHUB_BATCH).map((r) => `repo:${r}`).join(' ')
      + ` is:issue flatpak OR flatpark updated:>=${since}`;
    for (let page = 1; ; page++) {
      if (i || page > 1) await sleep(SEARCH_GAP_MS);
      const url = `https://api.github.com/search/issues?per_page=100&page=${page}&q=${encodeURIComponent(q)}`;
      const { body } = await getJson(url, ghHeaders());
      for (const it of body.items) {
        const repo = it.repository_url.split('/repos/')[1];
        const texts = [{ author: it.user.login, at: it.created_at, text: `${it.title}\n${it.body || ''}`, assoc: it.author_association }];
        if (it.comments) {
          for (const c of await ghAll(`${it.url}/comments?per_page=100&since=${since}`))
            texts.push({ author: c.user.login, at: c.created_at, text: c.body || '', assoc: c.author_association });
        }
        const apps = appsByRepo.get(repo) || appsByRepo.get(repo.toLowerCase()) || [];
        for (const app of apps)
          yield { app, url: it.html_url, title: it.title, created: it.created_at, state: it.state, texts };
      }
      if (body.items.length < 100) break;
    }
  }
}

async function* gitea({ host, repo }, app, since) {
  const base = `https://${host}/api/v1/repos/${repo}`;
  const seen = new Set();
  for (const kw of ['flatpak', 'flatpark']) {
    const { body } = await getJson(`${base}/issues?state=all&type=issues&limit=50&q=${kw}&since=${since}`);
    for (const it of body) {
      if (seen.has(it.number)) continue;
      seen.add(it.number);
      const texts = [{ author: it.user.login, at: it.created_at, text: `${it.title}\n${it.body || ''}` }];
      if (it.comments) {
        const { body: cs } = await getJson(`${base}/issues/${it.number}/comments?since=${since}`);
        for (const c of cs) texts.push({ author: c.user.login, at: c.created_at, text: c.body || '' });
      }
      yield { app, url: it.html_url, title: it.title, created: it.created_at, state: it.state, texts };
    }
  }
}

async function* gitlab({ host, repo }, app, since) {
  const pid = encodeURIComponent(repo);
  const seen = new Set();
  for (const kw of ['flatpak', 'flatpark']) {
    const { body } = await getJson(`https://${host}/api/v4/projects/${pid}/issues?per_page=100&search=${kw}&updated_after=${since}`);
    for (const it of body) {
      if (seen.has(it.iid)) continue;
      seen.add(it.iid);
      const texts = [{ author: it.author.username, at: it.created_at, text: `${it.title}\n${it.description || ''}` }];
      const { body: notes } = await getJson(`https://${host}/api/v4/projects/${pid}/issues/${it.iid}/notes?per_page=100`);
      for (const n of notes) if (!n.system) texts.push({ author: n.author.username, at: n.created_at, text: n.body || '' });
      yield { app, url: it.web_url, title: it.title, created: it.created_at, state: it.state, texts };
    }
  }
}

// ---- classification and rendering

// The Flatpak lines of a text name an app id, and it is not ours.
export function namesOtherId(text, id) {
  if (text.includes(id)) return false;
  return text.split('\n').filter((l) => FLATPAK_RE.test(l)).some((l) =>
    (l.match(APP_ID_RE) || []).some((x) => !PLATFORM_ID_RE.test(x) && !x.startsWith(`${id}.`)
      && x.toLowerCase() !== id.toLowerCase()));
}

export function classify(hit, since) {
  if (IGNORE_AUTHORS.has(hit.texts[0]?.author)) return null; // texts[0] is the issue itself
  const fresh = hit.texts.filter((t) => Date.parse(t.at) >= Date.parse(since)
    && !IGNORE_AUTHORS.has(t.author) && !t.author.endsWith('[bot]'));
  const strong = fresh.filter((t) => FLATPARK_RE.test(t.text));
  const weak = fresh.filter((t) => FLATPAK_RE.test(t.text) && !MAINTAINER.has(t.assoc)
    && !FLATHUB_RE.test(t.text) && !namesOtherId(t.text, hit.app.id));
  const marked = strong.length ? strong : weak;
  if (!marked.length) return null;
  const rx = strong.length ? FLATPARK_RE : FLATPAK_RE;
  const quote = marked.flatMap((t) => t.text.split('\n')).map((l) => l.trim()).find((l) => rx.test(l)) || '';
  return {
    cls: strong.length ? 'strong' : hit.app.upstreamFlatpak ? 'ambiguous' : 'likely',
    kind: Date.parse(hit.created) >= Date.parse(since) ? 'new issue' : 'new comment',
    authors: [...new Set(marked.map((t) => t.author))].sort(),
    quote: quote.length > 200 ? `${quote.slice(0, 200)}…` : quote,
  };
}

// Text from upstream, made safe to post: no @mentions, no #refs into this
// repo, no markdown that breaks the row.
export function defuse(s) {
  return quietUrl(s).replace(/@(?=[\w-])/g, '@\u200b').replace(/#(?=\d)/g, '#\u200b')
    .replace(/[[\]]/g, (c) => `\\${c}`).replace(/</g, '&lt;').replace(/\|/g, '\\|');
}

// Every github.com link, the issue's own and any inside a quote.
export const quietUrl = (s) => s.replace(/https:\/\/github\.com\//g, 'https://redirect.github.com/');

export function render({ since, watched, unwatched, rows }) {
  const sections = [
    ['strong', 'Names FlatPark'],
    ['likely', 'Flatpak, and upstream ships none: probably our package'],
    ['ambiguous', 'Flatpak, and upstream ships its own too: check which one'],
  ];
  const out = [
    `Upstream issues that mention Flatpak or FlatPark, written since ${since}.`,
    `Watched ${watched} app tracker(s); ${unwatched.length} app(s) have no public tracker to read.`,
    '',
    'For each one that is ours: fix it here, then answer upstream with the fix (PR link).',
    'Tick the box when it is handled; close this issue when every box is ticked.',
  ];
  for (const [cls, title] of sections) {
    const list = rows.filter((r) => r.cls === cls);
    if (!list.length) continue;
    const fold = cls === 'ambiguous';
    out.push('', fold ? `<details><summary><b>${title} (${list.length})</b></summary>` : `### ${title} (${list.length})`, '');
    for (const r of list) {
      out.push(`- [ ] ${r.ids.map((i) => `\`${i}\``).join(', ')}: [${defuse(r.title)}](${quietUrl(r.url)})`
        + ` (${r.kind}, ${r.state}, by ${r.authors.map((a) => `\`${a}\``).join(', ')})`);
      if (r.quote) out.push(`  > ${defuse(r.quote)}`);
    }
    if (fold) out.push('', '</details>');
  }
  return `${out.join('\n')}\n`;
}

// ---- main

async function main() {
  const args = process.argv.slice(2);
  const opt = { hours: 24, apps: new Set(), registry: join(fileURLToPath(import.meta.url), '../..') };
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === '--hours') opt.hours = Number(args[++i]);
    else if (a === '--since') opt.since = new Date(args[++i]).toISOString();
    else if (a === '--app') opt.apps.add(args[++i]);
    else if (a === '--registry') opt.registry = args[++i];
    else if (a === '--rev') opt.rev = args[++i];
    else if (a === '--json') opt.json = args[++i];
    else { console.error(`unknown argument: ${a}`); process.exit(2); }
  }
  const since = (opt.since || new Date(Date.now() - opt.hours * 3600e3).toISOString()).replace(/\.\d+Z$/, 'Z');

  const apps = loadRegistry(opt.registry, opt.rev, opt.apps);
  const byRepo = new Map(), others = [], unwatched = [];
  for (const app of apps) {
    const f = forgeOf(app.source);
    if (!f) unwatched.push(app.id);
    else if (f.kind === 'github') byRepo.set(f.repo, [...(byRepo.get(f.repo) || []), app]);
    else others.push([f, app]);
  }

  const hits = [];
  for await (const h of github(byRepo, since)) hits.push(h);
  for (const [f, app] of others) {
    try {
      for await (const h of (f.kind === 'gitlab' ? gitlab : gitea)(f, app, since)) hits.push(h);
    } catch (e) {
      unwatched.push(app.id);
      console.error(`upstream-watch: ${app.id}: ${f.host} unreadable (${e.message})`);
    }
  }

  const byUrl = new Map();
  for (const h of hits) {
    const c = classify(h, since);
    if (!c) continue;
    const repo = h.url.startsWith('https://github.com/') ? h.url.split('/').slice(3, 5).join('/') : '';
    const row = byUrl.get(h.url) || { ...c, url: h.url, repo, title: h.title, state: h.state, ids: [] };
    row.ids.push(h.app.id);
    byUrl.set(h.url, row);
  }
  // upstream.manifest misses upstreams that only attach a .flatpak bundle to
  // their releases (Stud, Ardia): ask GitHub once per repo that has a hit.
  const shipsBundle = new Map();
  for (const row of byUrl.values()) {
    if (row.cls !== 'likely' || !row.repo) continue;
    if (!shipsBundle.has(row.repo)) {
      let yes = false;
      try {
        // `latest` is the newest non-prerelease; Ardia's prerelease engine
        // builds would push it out of a short list.
        const { body } = await getJson(`https://api.github.com/repos/${row.repo}/releases/latest`, ghHeaders());
        yes = body.assets.some((a) => /\.flatpak(ref)?$/i.test(a.name));
      } catch { /* no releases */ }
      shipsBundle.set(row.repo, yes);
    }
    if (shipsBundle.get(row.repo)) row.cls = 'ambiguous';
  }
  const rows = [...byUrl.values()];
  const watched = apps.length - unwatched.length;
  process.stdout.write(render({ since, watched, unwatched, rows }));
  const count = (c) => rows.filter((r) => r.cls === c).length;
  if (opt.json) writeFileSync(opt.json, JSON.stringify({
    since, count: rows.length, ours: count('strong') + count('likely'), check: count('ambiguous'), rows,
  }, null, 2));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main().catch((e) => { console.error(e); process.exit(1); });
}
