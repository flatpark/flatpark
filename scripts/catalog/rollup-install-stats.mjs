#!/usr/bin/env node
// Roll the install-stats Worker's Analytics Engine rows up into the public,
// durable aggregates served from dl.flatpark.org/stats/:
//
//   daily/<YYYY-MM-DD>.json  {date, apps: {<id>: {installs, updates,
//                                                 commits?: {<arch>: {<commit>: n}}}}}
//   totals.json              {generated, since, through,
//                             apps: {<id>: {installs, updates, installs30, updates30,
//                                           downloads, active}}}
//
// `commits` maps each arch to its pulled commits and their pulls (installs +
// updates) that day. It is absent on days, and for rows, from before the Worker
// recorded the commit (2026-10-04) — those still count toward
// installs/updates/downloads, they just cannot place a pull on a version. Daily
// files written before arches were told apart (through 2026-10-10, when every
// app was x86_64 only) hold a flat {<commit>: n}, read as x86_64.
//
// `downloads` is every pull, installs + updates. `active` estimates how many
// installations are in use: the repo keeps one version per ref, so each
// installation pulls a given commit once, and pulls of one commit ≈
// installations that reached it. A version released yesterday has not been
// pulled by everyone yet, so per arch it takes the most-pulled commit among
// those pulled in the last 30 days, counting each such commit's pulls on every
// day it was ever pulled. Each arch is its own ref with its own commits, so
// `active` is the sum of those per-arch figures. It is null until the app has
// any commit-tagged pull. Installations that never update are invisible to it,
// so it is a floor.
//
// Analytics Engine keeps rows for three months, so the daily files are the
// record. The script works on a local mirror of stats/ (the workflow syncs it
// from R2 and back): it writes a daily file for every finished UTC day in the
// backfill window that does not have one yet — a missed run heals itself on
// the next — and then recomputes totals.json from all daily files, so running
// it twice never double-counts.
//
// Pulls from cloud networks are dropped: the public numbers are meant to
// count people, and nearly all data-center pulls are CI runners preinstalling
// apps into OS images (in December 2026 they were three quarters of all
// installs, ~10k a week for four tunaOS apps from GitHub Actions alone).
// They are told apart by the network Cloudflare reports (blob13, the ASN),
// using CLOUD_ASNS below: the big clouds and CI hosts only. Consumer VPN
// exits (Cloudflare WARP, M247, Datacamp) are people and stay counted, and
// so does the long tail of small VPS hosts, a few pulls a week in all. Rows
// from before the Worker recorded the ASN (through 2026-10-17) cannot be
// told apart and are all kept; CI was a few dozen pulls a week then.
//
// Only ids that are in the registry right now are kept. Flatpak-Ref is a
// client-sent header, so anything else is noise (or someone typing curl), and
// a de-listed app drops out of the totals with its directory.
//
// A renamed app is the exception: an end-of-life entry with `rebase`
// (config/end-of-life.yml) says the old id is the same app under a new name.
// Its rows are still kept, under the old id, as long as the id it was renamed
// to (following renames of renames) is in the registry. Daily files record
// what was pulled, so they keep the old id; totals.json folds it into the
// new one, so the app keeps its history and the pulls of copies not yet
// moved over. `active` needs nothing special: the old id's commits stop being
// pulled, so after 30 days only the new id's count.
//
// The move itself counts twice. `flatpak update` installs the new id fresh
// (another ref, so no Flatpak-Upgrade-From), and nothing in the request tells
// it from a new install. Each installation that moves over is one more
// install, in installs and, for the 30 days after the rename, in installs30.
// That is left as it is: a rename is rare, the bump wears off, and any
// correction would be a guess.
//
// Env: STATS_DIR (local stats/ mirror), REGISTRY_DIR, EOL_FILE (default
// config/end-of-life.yml; a missing file means no renames), CF_ACCOUNT_ID,
// CF_ANALYTICS_TOKEN. STATS_REBUILD_FROM (a UTC date): rewrite every daily
// file from that day on, even ones that exist, from Analytics Engine — for
// when what a day counts changes; it must be inside Analytics Engine's three
// months, or the older days' only record would be lost. Tests: STATS_TODAY (UTC date that counts as today),
// STATS_SQL_FIXTURE (dir of <date>.json SQL responses, used instead of the API).
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const DATASET = 'flatpark_installs';
const BACKFILL_DAYS = 7;
// Analytics Engine keeps three months; a rebuild must stay well inside them.
const RETENTION_DAYS = 85;

// Cloud and CI networks whose pulls are not counted (see above).
const CLOUD_ASNS = [
  '8075', // Microsoft (Azure, GitHub Actions runners)
  '16509', '14618', '8987', // Amazon AWS
  '15169', '396982', '19527', '43515', // Google, Google Cloud
  '31898', // Oracle Cloud
  '45102', '37963', // Alibaba Cloud
  '132203', '45090', // Tencent Cloud
  '135377', // UCloud
  '24940', // Hetzner
  '16276', // OVH
  '14061', // DigitalOcean
  '63949', // Linode (Akamai)
  '20473', // Vultr
  '51167', // Contabo
];

const scriptDir = dirname(fileURLToPath(import.meta.url));
const statsDir = process.env.STATS_DIR || 'stats';
const registryDir = process.env.REGISTRY_DIR || 'registry';
const dailyDir = join(statsDir, 'daily');

const day = (d) => d.toISOString().slice(0, 10);
const addDays = (date, n) => {
  const d = new Date(`${date}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return day(d);
};
const today = process.env.STATS_TODAY || day(new Date());

const known = new Set(
  readdirSync(registryDir, { withFileTypes: true })
    .filter((e) => e.isDirectory() && existsSync(join(registryDir, e.name, 'flatpark.yml')))
    .map((e) => e.name),
);

// old id -> the id it was renamed to, from end-of-life entries with `rebase`.
const eolFile = process.env.EOL_FILE || join(scriptDir, '..', '..', 'config', 'end-of-life.yml');
const renamedTo = new Map();
if (existsSync(eolFile)) {
  const lines = execFileSync(process.execPath, [join(scriptDir, '..', 'lib', 'read-eol.mjs'), eolFile], { encoding: 'utf8' });
  for (const line of lines.split('\n')) {
    const [id, , , rebase] = line.split('\t');
    if (id && rebase && rebase !== '-') renamedTo.set(id, rebase);
  }
}
// The id an id is counted under now: itself, or the end of its renames.
function currentId(id) {
  const seen = new Set();
  while (renamedTo.has(id) && !seen.has(id)) {
    seen.add(id);
    id = renamedTo.get(id);
  }
  return id;
}

async function query(date) {
  const fixture = process.env.STATS_SQL_FIXTURE;
  if (fixture) {
    const f = join(fixture, `${date}.json`);
    return existsSync(f) ? JSON.parse(readFileSync(f, 'utf8')) : { data: [] };
  }
  const account = process.env.CF_ACCOUNT_ID;
  const token = process.env.CF_ANALYTICS_TOKEN;
  if (!account || !token) throw new Error('set CF_ACCOUNT_ID and CF_ANALYTICS_TOKEN');
  // _sample_interval: Analytics Engine may sample under load; each row then
  // stands for that many points, so it is summed rather than counted.
  // blob6 (commit) reads back as "" on rows written before it existed.
  // blob13 (ASN) reads back as "" before 2026-10-18, so those rows are kept.
  // Cloud rows are labelled rather than filtered out here so the rule is
  // applied (and tested) in toDaily.
  const cloud = CLOUD_ASNS.map((a) => `'${a}'`).join(', ');
  const sql = `SELECT blob1 AS id, blob2 AS kind, blob3 AS arch, blob6 AS commit,
  if(blob13 IN (${cloud}), 'cloud', '') AS net, SUM(_sample_interval) AS n
FROM ${DATASET}
WHERE timestamp >= toDateTime('${date} 00:00:00')
  AND timestamp < toDateTime('${addDays(date, 1)} 00:00:00')
GROUP BY id, kind, arch, commit, net
FORMAT JSON`;
  const res = await fetch(`https://api.cloudflare.com/client/v4/accounts/${account}/analytics_engine/sql`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}` },
    body: sql,
  });
  if (!res.ok) throw new Error(`SQL API ${res.status} for ${date}: ${(await res.text()).slice(0, 300)}`);
  return res.json();
}

// The arch every commit in a pre-arch (flat) daily `commits` map belongs to.
const LEGACY_ARCH = 'x86_64';

// A daily `commits` map as [arch, commit, pulls] triples, either shape.
function commitPulls(commits) {
  const out = [];
  for (const [k, v] of Object.entries(commits ?? {})) {
    if (typeof v === 'number') out.push([LEGACY_ARCH, k, v]);
    else for (const [commit, n] of Object.entries(v)) out.push([k, commit, n]);
  }
  return out;
}

function toDaily(date, result) {
  const apps = {};
  for (const row of result.data ?? []) {
    if (!known.has(currentId(row.id)) || row.net === 'cloud') continue;
    const key = row.kind === 'update' ? 'updates' : row.kind === 'install' ? 'installs' : null;
    if (!key) continue;
    const n = Number(row.n) || 0;
    const a = (apps[row.id] ??= { installs: 0, updates: 0 });
    a[key] += n;
    if (/^[0-9a-f]{64}$/.test(row.commit ?? '')) {
      const byArch = ((a.commits ??= {})[row.arch || LEGACY_ARCH] ??= {});
      byArch[row.commit] = (byArch[row.commit] ?? 0) + n;
    }
  }
  return { date, apps };
}

const rebuildFrom = process.env.STATS_REBUILD_FROM || '';
if (rebuildFrom) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(rebuildFrom)) throw new Error(`STATS_REBUILD_FROM: not a date: ${rebuildFrom}`);
  if (rebuildFrom < addDays(today, -RETENTION_DAYS)) {
    throw new Error(`STATS_REBUILD_FROM ${rebuildFrom} is older than ${RETENTION_DAYS} days: Analytics Engine may have forgotten it`);
  }
}
const start = rebuildFrom && rebuildFrom < addDays(today, -BACKFILL_DAYS) ? rebuildFrom : addDays(today, -BACKFILL_DAYS);

mkdirSync(dailyDir, { recursive: true });
let written = 0;
for (let date = start; date < today; date = addDays(date, 1)) {
  const file = join(dailyDir, `${date}.json`);
  if (existsSync(file) && !(rebuildFrom && date >= rebuildFrom)) continue;
  writeFileSync(file, JSON.stringify(toDaily(date, await query(date))) + '\n');
  written += 1;
}

const dailies = readdirSync(dailyDir)
  .filter((f) => /^\d{4}-\d{2}-\d{2}\.json$/.test(f))
  .sort()
  .map((f) => JSON.parse(readFileSync(join(dailyDir, f), 'utf8')));
const recentFrom = addDays(today, -30);
const apps = {};
const pulls = {}; // id -> arch -> commit -> pulls, all time
const recent = {}; // id -> arch -> commits pulled in the last 30 days
let since = null;
for (const d of dailies) {
  for (const [dailyId, c] of Object.entries(d.apps)) {
    const id = currentId(dailyId);
    if (!known.has(id)) continue;
    if (c.installs || c.updates) since ??= d.date;
    const a = (apps[id] ??= { installs: 0, updates: 0, installs30: 0, updates30: 0 });
    a.installs += c.installs;
    a.updates += c.updates;
    if (d.date >= recentFrom) {
      a.installs30 += c.installs;
      a.updates30 += c.updates;
    }
    for (const [arch, commit, n] of commitPulls(c.commits)) {
      const p = ((pulls[id] ??= {})[arch] ??= {});
      p[commit] = (p[commit] ?? 0) + n;
      if (d.date >= recentFrom) ((recent[id] ??= {})[arch] ??= new Set()).add(commit);
    }
  }
}
for (const [id, a] of Object.entries(apps)) {
  a.downloads = a.installs + a.updates;
  const arches = Object.entries(recent[id] ?? {});
  a.active = arches.length
    ? arches.reduce((sum, [arch, seen]) => sum + Math.max(...[...seen].map((c) => pulls[id][arch][c])), 0)
    : null;
}
const totals = {
  generated: new Date().toISOString(),
  since,
  through: dailies.at(-1)?.date ?? null,
  apps: Object.fromEntries(Object.entries(apps).sort(([a], [b]) => a.localeCompare(b))),
};
writeFileSync(join(statsDir, 'totals.json'), JSON.stringify(totals, null, 2) + '\n');
console.log(`[stats] wrote ${written} new day(s); totals cover ${Object.keys(apps).length} app(s) through ${totals.through}`);
