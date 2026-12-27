// Batch-check the external URLs the site hotlinks (screenshots, homepage,
// help, license, source). Reads enriched apps/<id>.json from the data dir.
// LINK_CHECK_EXTRA_DATA names a TSV of extra-data pins (app, url, size), one
// per line, which scripts/check-links.sh lists from the manifests: each must
// answer and still be the pinned size, or installs of that app fail.
// Human summary by default, --json for machine output. Exits 1 if any link
// is broken so CI / a remediation job can act on it. LINK_CHECK_JSON_OUT also
// writes the JSON report to that file, next to the human summary — the
// workflows want both, and stdout is shared with the data regeneration.
import { readFileSync, readdirSync, existsSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fetchPublic } from '../../scripts/lib/public-http.mjs';

const dataDir = process.env.FLATPARK_DATA_DIR || 'public';
const appsDir = join(dataDir, 'apps');
const asJson = process.argv.includes('--json');
// Requests in flight at once, and at most PER_HOST of them to one host. The
// catalog's links are mostly github.com and raw.githubusercontent.com, so a
// single limit of 8 left the sweep queued behind those two; 8 per host is what
// either of them got before, the rest of the hosts now run beside them.
const CONCURRENCY = Number(process.env.LINK_CHECK_CONCURRENCY || 32);
const PER_HOST = Number(process.env.LINK_CHECK_PER_HOST || 8);
const TIMEOUT = Number(process.env.LINK_CHECK_TIMEOUT_MS || 10000);

// Errors that prove the host is live and reachable in a real browser, but that
// Node's stricter fetch/OpenSSL policy refuses. These reach TLS handshake with a
// running server (a down host fails earlier with ENOTFOUND/ECONNREFUSED/timeout),
// so they are warnings, not broken links. Legacy renegotiation is the known case
// (some vendor sites still require it; browsers allow it).
const SOFT_OK_CODES = new Set(['ERR_SSL_UNSAFE_LEGACY_RENEGOTIATION_DISABLED']);

// Transport-level failures that say nothing about whether the URL exists: a
// connect timeout or a reset is a property of the path between this runner and
// the host, and the same URL routinely answers from another region. Retried
// with backoff before they are believed.
// UND_ERR_SOCKET is how undici surfaces a peer that closed the connection.
const NET_ERRORS = new Set([
  'timeout',
  'ETIMEDOUT',
  'ECONNRESET',
  'EAI_AGAIN',
  'UND_ERR_SOCKET',
  'UND_ERR_CONNECT_TIMEOUT',
]);
const RETRIES = Number(process.env.LINK_CHECK_RETRIES || 2);

// Certificate errors: the server is up and answering, but the TLS handshake is
// refused. Never waived on their own — only for SOFT_OK_HOSTS below.
const TLS_ERRORS = new Set([
  'CERT_HAS_EXPIRED',
  'UNABLE_TO_VERIFY_LEAF_SIGNATURE',
  'UNABLE_TO_GET_ISSUER_CERT_LOCALLY',
]);

// Hosts whose links are verified by hand and must not fail the build on a
// NET_ERRORS or TLS_ERRORS code — a vendor site that answers in a browser but
// is not consistently routable from GitHub's runners, or that lets its
// certificate lapse. Only transport errors are waived: an HTTP 404 or 500 from
// these hosts is still a broken link.
// LINK_CHECK_SOFT_OK_HOSTS appends to it (used by the tests).
const SOFT_OK_HOSTS = new Set([
  // Analog Devices (com.analog.LTspice): times out from GitHub's runners but
  // answers 200 in a browser (#830).
  'www.analog.com',
  'ez.analog.com',
  // TRF3 (br.jus.cnj.PJeOfficePro): the court's site serves an expired
  // certificate; the pages are still the app's only homepage and docs (#878).
  'pjeoffice.trf3.jus.br',
  // Griffel's Forgejo (monster.rollenspiel.Griffel): times out from GitHub's
  // runners but answers 200 elsewhere (checked 2026-12-27).
  'git.rollenspiel.monster',
  ...(process.env.LINK_CHECK_SOFT_OK_HOSTS || '').split(',').filter(Boolean),
]);

// GitLab instances that answer automated clients with an HTTP error on issue
// tracker pages a browser opens fine: gitlab.gnome.org gives a non-browser
// client a 404 and one with a browser User-Agent a 406 (#1376), and it sends
// any client to its sign-in page, which answers 200, for a project that is gone
// or private. For such a page (`<project>/-/issues`), after one of those
// answers, the GitLab API decides: `api/v4/projects/<project>/issues` answers automated
// clients, with 200 when the project's issues are open to everyone and 404
// when the project is gone or keeps its issues private, so a tracker that
// really is closed still counts as broken. Never for screenshots, which our
// pages hotlink. Any other link that lands on the sign-in page points at a
// project that is gone or private, and is broken. A 429 from the API (rate
// limit) says nothing about the link, so it is only a warning.
// LINK_CHECK_GITLAB_HOSTS adds hosts (used by the tests).
const GITLAB_ISSUE_HOSTS = new Set([
  'gitlab.gnome.org',
  ...(process.env.LINK_CHECK_GITLAB_HOSTS || '').split(',').filter(Boolean),
]);

// The API URL that tells whether the issue tracker at @entry's URL is open,
// or null when the URL is not one to ask about.
function gitlabIssuesApi(entry, res) {
  if (entry.type === 'screenshot') return null;
  let url;
  let landed;
  try {
    url = new URL(entry.url);
    landed = new URL(res.url || entry.url);
  } catch {
    return null;
  }
  const signIn = landed.hostname === url.hostname && landed.pathname === '/users/sign_in';
  if (res.status !== 404 && res.status !== 406 && !signIn) return null;
  if (!GITLAB_ISSUE_HOSTS.has(url.hostname)) return null;
  const m = url.pathname.match(/^\/(.+?)\/-\/issues\/?$/);
  if (!m) return null;
  return `${url.origin}/api/v4/projects/${encodeURIComponent(m[1])}/issues?per_page=1`;
}

// Whether @res for @entry landed on a GitLab host's sign-in page.
function gitlabSignIn(entry, res) {
  try {
    const url = new URL(entry.url);
    const landed = new URL(res.url || entry.url);
    return GITLAB_ISSUE_HOSTS.has(url.hostname) && landed.hostname === url.hostname &&
      landed.pathname === '/users/sign_in';
  } catch {
    return false;
  }
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function hostOf(url) {
  try {
    return new URL(url).hostname;
  } catch {
    return '';
  }
}

const OWN_TRACKER = /^https:\/\/github\.com\/flatpark\/flatpark(?:\/|$)/i;

function collect() {
  const urls = [];
  if (!existsSync(appsDir)) return urls;
  for (const f of readdirSync(appsDir).filter((n) => n.endsWith('.json'))) {
    const app = JSON.parse(readFileSync(join(appsDir, f), 'utf8'));
    const add = (type, url) => {
      if (typeof url !== 'string' || !/^https?:\/\//.test(url)) return;
      // FlatPark's own tracker (every metainfo bugtracker is its prefilled
      // bug form) is ours: probing it once per app says nothing and spends
      // the GitHub rate limit.
      if (OWN_TRACKER.test(url)) return;
      urls.push({ app: app.id, type, url });
    };
    for (const s of app.screenshots || []) {
      // A screenshot committed in the registry is linked on main, where it only
      // appears once its PR merges; enrich already looked for the file itself.
      if (s.registryFile) {
        urls.push({ app: app.id, type: 'screenshot', url: s.registryFile, local: true, missing: !!s.missing });
        continue;
      }
      add('screenshot', s.remoteUrl || s.url);
    }
    add('website', app.website);
    for (const [k, v] of Object.entries(app.urls || {})) add(`url:${k}`, v);
    if (app.license?.url) add('license', app.license.url);
    add('source', app.sourceUrl);
    add('upstream_issues', app.upstreamIssues);
  }
  const pinsFile = process.env.LINK_CHECK_EXTRA_DATA;
  if (pinsFile && existsSync(pinsFile)) {
    for (const line of readFileSync(pinsFile, 'utf8').split('\n')) {
      const [app, url, size] = line.split('\t');
      if (app && /^https?:\/\//.test(url || '')) urls.push({ app, type: 'extra-data', url, size: Number(size) });
    }
  }
  const seen = new Set();
  return urls.filter((u) => {
    const k = `${u.app}|${u.type}|${u.url}`;
    if (seen.has(k)) return false;
    seen.add(k);
    return true;
  });
}

function request(method, url) {
  return fetchPublic(url, { method, signal: AbortSignal.timeout(TIMEOUT) });
}

// An extra-data pin is downloaded by flatpak itself, so nothing a browser
// would clear applies: a 403 is a failed install, and the payload must still be
// the size the manifest pins (flatpak checks it before the sha256), which also
// catches an upstream re-uploading different bytes under the same URL. Only the
// headers are read; a GET fallback is cancelled before the body comes down.
function judgePin(entry, res) {
  if (!res.ok) return { ...entry, status: res.status, ok: false };
  const len = res.headers.get('content-length');
  if (len !== null && entry.size && Number(len) !== entry.size) {
    return { ...entry, status: `size ${len}, pinned ${entry.size}`, ok: false };
  }
  return { ...entry, status: res.status, ok: true };
}

async function probe(entry) {
  try {
    // Prefer HEAD, but it is only a hint: plenty of servers and CDNs reject or
    // mishandle it (block hotlinking, 405/501, or answer a blanket 404/400 to
    // every HEAD while serving the same URL fine over GET — CodeBuddy's site
    // does exactly this). So on a missing HEAD or any non-2xx HEAD, confirm with
    // a GET before believing it. A genuinely dead URL still fails the GET.
    let res = await request('HEAD', entry.url).catch((error) => {
      if (error.code === 'ERR_NON_PUBLIC_URL') throw error;
      return null;
    });
    if (!res || !res.ok) {
      res = await request('GET', entry.url);
    }
    // A 403 that survives the GET fallback means the host answered but refuses
    // automated clients — Cloudflare-style bot/region gating that a real browser
    // clears (a dead host fails earlier with ENOTFOUND/ECONNREFUSED/timeout, and
    // often varies by the runner's region). Treat it as reachable-but-blocked for
    // informational links (website, docs, license), where the URL only has to
    // open in the user's browser. Keep it a hard failure for screenshots: those
    // are hotlinked into our own pages, so a 403 there is a genuinely broken
    // image, not a false positive.
    if (entry.type === 'extra-data') {
      const out = judgePin(entry, res);
      try { await res.body?.cancel(); } catch {}
      return out;
    }
    // A 429 says the same thing: the host is up and is rate-limiting us.
    if ((res.status === 403 || res.status === 429) && entry.type !== 'screenshot') {
      try { await res.body?.cancel(); } catch {}
      return { ...entry, status: res.status, ok: true, warn: true };
    }
    const issuesApi = gitlabIssuesApi(entry, res);
    if (issuesApi) {
      try { await res.body?.cancel(); } catch {}
      const api = await request('GET', issuesApi);
      try { await api.body?.cancel(); } catch {}
      if (api.status === 429) return { ...entry, status: `${res.status}, issues API 429`, ok: true, warn: true };
      return { ...entry, status: `${res.status}, issues API ${api.status}`, ok: api.ok };
    }
    if (gitlabSignIn(entry, res)) {
      try { await res.body?.cancel(); } catch {}
      return { ...entry, status: `${res.status}, sign-in page`, ok: false };
    }
    const out = { ...entry, status: res.status, ok: res.ok };
    try { await res.body?.cancel(); } catch {}
    return out;
  } catch (e) {
    const error = ['AbortError', 'TimeoutError'].includes(e.name) ? 'timeout' : (e.cause?.code || e.code || e.message);
    if (SOFT_OK_CODES.has(error)) return { ...entry, status: error, ok: true, warn: true };
    return { ...entry, status: 0, ok: false, error };
  }
}

async function check(entry) {
  if (entry.local) {
    const { missing, ...rest } = entry;
    return { ...rest, status: missing ? 'not in the registry' : 'in the registry', ok: !missing };
  }
  let res = await probe(entry);
  for (let i = 1; i <= RETRIES && !res.ok && NET_ERRORS.has(res.error); i++) {
    await sleep(500 * 2 ** (i - 1));
    res = await probe(entry);
  }
  const waivable = NET_ERRORS.has(res.error) || TLS_ERRORS.has(res.error);
  if (!res.ok && waivable && SOFT_OK_HOSTS.has(hostOf(entry.url))) {
    return { ...entry, status: res.error, ok: true, warn: true };
  }
  return res;
}

// Run fn over items, n at a time and at most perHost at a time against one
// host; results come back in the items' order.
async function pool(items, n, perHost, fn) {
  const out = new Array(items.length);
  const pending = items.map((_, i) => i);
  const active = new Map();
  let wake = [];
  const notify = () => { const w = wake; wake = []; for (const r of w) r(); };
  const take = () => {
    const at = pending.findIndex((i) => (active.get(hostOf(items[i].url)) || 0) < perHost);
    return at < 0 ? -1 : pending.splice(at, 1)[0];
  };
  await Promise.all(
    Array.from({ length: Math.min(n, items.length) || 1 }, async () => {
      while (pending.length) {
        const idx = take();
        if (idx < 0) { await new Promise((r) => wake.push(r)); continue; }
        const host = hostOf(items[idx].url);
        active.set(host, (active.get(host) || 0) + 1);
        try {
          out[idx] = await fn(items[idx]);
        } finally {
          active.set(host, active.get(host) - 1);
          notify();
        }
      }
    }),
  );
  return out;
}

// Many apps link the same URL (a license text, a shared homepage, one upstream
// for a family of apps): it is probed once and its answer given to each. The
// key keeps apart what is judged differently: a screenshot is held to a 403,
// a pin to its size.
const probeKey = (e) =>
  `${e.type === 'screenshot' || e.type === 'extra-data' ? e.type : 'page'}|${e.size || ''}|${e.url}`;

const entries = collect();
const unique = new Map();
for (const e of entries) if (!e.local && !unique.has(probeKey(e))) unique.set(probeKey(e), e);
const probed = new Map();
const firsts = [...unique.values()];
(await pool(firsts, CONCURRENCY, PER_HOST, check)).forEach((r, i) => probed.set(probeKey(firsts[i]), r));
const results = await Promise.all(
  entries.map(async (e) => (e.local ? check(e) : { ...probed.get(probeKey(e)), app: e.app, type: e.type })),
);
const broken = results.filter((r) => !r.ok);
const warned = results.filter((r) => r.warn);

const report = { checked: results.length, broken: broken.length, warned: warned.length, results };
if (process.env.LINK_CHECK_JSON_OUT) writeFileSync(process.env.LINK_CHECK_JSON_OUT, JSON.stringify(report, null, 2));
if (asJson) {
  console.log(JSON.stringify(report, null, 2));
} else {
  console.log(`[check-links] checked ${results.length} link(s)`);
  if (warned.length > 0) {
    console.log(`[check-links] ${warned.length} reachable but skipped (bot/region-gated, rate-limited or client TLS policy; OK in browsers):`);
    for (const w of warned) console.log(`  ~ ${w.app}  [${w.type}]  ${w.status}  ${w.url}`);
  }
  if (broken.length === 0) {
    console.log('[check-links] all links OK');
  } else {
    console.log(`[check-links] ${broken.length} broken:`);
    for (const b of broken) {
      console.log(`  x ${b.app}  [${b.type}]  ${b.status || b.error}  ${b.url}`);
    }
  }
}

process.exit(broken.length > 0 ? 1 : 0);
