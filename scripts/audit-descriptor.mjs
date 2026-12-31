#!/usr/bin/env node
// Audit a FlatPark registry descriptor + its manifest against the review-bar
// guardrails (see docs/reviewers/review-runbook.md). The build fields use
// the same line scan as read-descriptor.mjs. Structured catalog details use
// the site's existing YAML parser.
//
//   node scripts/audit-descriptor.mjs <flatpark.yml>
//
// Exit 0 = no hard failures (warnings allowed); exit 1 = hard failure(s).
// Hard failures print `FAIL: ...`; advisory findings print `WARN: ...`.
import { createRequire } from 'node:module';
import { catalogDetails, hasCatalogDetails, upstreamIssuesProblem } from './lib/catalog-details.mjs';
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readManifestHead } from './lib/read-extension-points.mjs';
import { DESKTOP_SUBSECTIONS, SECTION_MAP, SUBSECTIONS, sectionFor } from './lib/catalog-sections.mjs';
import { DescriptorError, parse as parseDescriptor } from './read-descriptor.mjs';
import { parseDirectives } from './lib/manifest-directives.mjs';
import { baseFs, isEscape, needsDeclaration } from './lib/permission-levels.mjs';
import { MISE_DIRECTORY, MISE_DOCS, MISE_ID, MISE_VERSION, misePathProblem, pathArg } from './lib/flatpark-mise.mjs';

const file = process.argv[2];
if (file === '--needs-site-deps') {
  const files = process.argv.slice(3);
  process.stdout.write(files.some((path) => hasCatalogDetails(readFileSync(path, 'utf8'))) ? 'true\n' : 'false\n');
  process.exit(0);
}
if (!file) {
  process.stderr.write('usage: audit-descriptor.mjs <flatpark.yml>\n');
  process.exit(2);
}

const fails = [];
const warns = [];
const fail = (m) => fails.push(m);
const warn = (m) => warns.push(m);

const readText = (p) => readFileSync(p, 'utf8').replace(/\r/g, '');
const indentOf = (l) => l.length - l.replace(/^\s+/, '').length;
// A plain scalar ends at ` #`: the rest of the line is a YAML comment.
const uncomment = (v) => (/^["']/.test(v.trim()) ? v : v.replace(/\s+#.*$/, ''));
function unquote(v) {
  v = v.trim();
  if (v === '' || v === '~' || v === 'null') return '';
  const c = v[0];
  if ((c === '"' || c === "'") && v[v.length - 1] === c) return v.slice(1, -1);
  return v;
}

// --- descriptor: build.manifest, update.{command,auto,review,major_review}, policy.{proprietary,dangerous_permissions}
let descText;
try {
  descText = readText(file);
} catch (e) {
  process.stderr.write(`FAIL: cannot read ${file}: ${e.message || e}\n`);
  process.exit(1);
}

// Keep legacy fields on the line scanner. Parse YAML when a structured
// detail is present so the audit and the exporter validate the same values.
if (hasCatalogDetails(descText)) {
  try {
    const siteRequire = createRequire(new URL('../site/package.json', import.meta.url));
    catalogDetails(siteRequire('yaml').parse(descText)?.catalog);
  } catch (e) {
    fail(e.code === 'MODULE_NOT_FOUND'
      ? 'install site dependencies (npm ci --prefix site) to audit structured catalog details'
      : e.message);
  }
}

let appId = '';
let sourceUrl = '';
let manifestName = '';
let extendsId = '';
let sharedRaw = null; // build.shared as written
let buildBranch = '';
let updateCommand = '';
let updateAuto = null;
let staleIgnore = null;
let updateReview = null;
let updateMajorReview = null;
let proprietary = null;
let upstreamSeen = false;
let starsRepo = null;
let upstreamIssues = null;
let category = null;
let iface = null; // catalog.interface: gui (default) | cli | web
let upstreamManifest = '';
let upstreamList = null;
// policy.dangerous_permissions: [{ permission, reason, legacy }]. `legacy` is
// an entry still written as a bare string, with no reason to show.
const dangerEntries = [];
const packagingKinds = [];
const UPSTREAM_LISTS = {
  accept_missing_modules: [],
  accept_extra_modules: [],
};
{
  let section = null;
  let inDanger = false;
  let dItem = null; // the dangerous_permissions entry being read
  let dDash = -1; // the indent of its `- `
  let reasonInd = -1; // >= 0 while reading its reason's continuation lines
  // A key of an entry: `permission:` or `reason:`, at column `col`.
  const entryKey = (k, v, col) => {
    if (k === 'permission') dItem.permission = unquote(uncomment(v));
    else if (k === 'reason') {
      dItem.reason = /^[>|][+-]?$/.test(v.trim()) ? '' : v.trim();
      reasonInd = col;
    } else fail(`policy.dangerous_permissions: unknown key ${k} in an entry (permission, reason)`);
  };
  for (const raw of descText.split('\n')) {
    if (!raw.trim() || /^\s*#/.test(raw)) continue;
    const ind = indentOf(raw);
    const s = raw.trim();
    if (reasonInd >= 0) {
      if (ind > reasonInd) { dItem.reason += ' ' + s; continue; }
      reasonInd = -1;
    }
    if (dItem) {
      const km = !s.startsWith('- ') && ind > dDash && s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
      if (km) { entryKey(km[1], km[2], ind); continue; }
      dItem = null;
    }
    if (ind === 0) {
      inDanger = false;
      upstreamList = null;
      const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
      if (m && m[1] === 'id' && m[2] !== '') appId = unquote(m[2]);
      if (m && m[1] === 'source_url' && m[2] !== '') sourceUrl = unquote(m[2]);
      section = m && m[2] === '' ? m[1] : null;
      continue;
    }
    if (section === 'packaging') {
      const km = s.match(/^(?:-\s+)?kind:\s*(.*)$/);
      if (km) packagingKinds.push(unquote(km[1]));
      continue;
    }
    if (s.startsWith('- ')) {
      if (section === 'policy' && inDanger) {
        const item = s.slice(2).trim();
        const km = item.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
        if (km) {
          dItem = { permission: '', reason: null, legacy: false };
          dDash = ind;
          dangerEntries.push(dItem);
          entryKey(km[1], km[2], ind + 2);
        } else if (item.startsWith('{')) {
          fail('policy.dangerous_permissions: write an entry as a block (- permission: … / reason: …), not {…}');
        } else dangerEntries.push({ permission: unquote(uncomment(item)), reason: null, legacy: true });
      }
      else if (section === 'upstream' && upstreamList) UPSTREAM_LISTS[upstreamList].push(unquote(s.slice(2)));
      continue;
    }
    const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
    if (!m) continue;
    const [, k, v] = m;
    if (section === 'build' && k === 'manifest') manifestName = unquote(v);
    else if (section === 'build' && k === 'extends') extendsId = unquote(v);
    else if (section === 'build' && k === 'shared') sharedRaw = unquote(v);
    else if (section === 'build' && k === 'branch') buildBranch = unquote(v);
    else if (section === 'catalog' && k === 'stars_repo') starsRepo = unquote(v);
    else if (section === 'catalog' && k === 'upstream_issues') upstreamIssues = unquote(v);
    else if (section === 'catalog' && k === 'source_public') {
      if (unquote(v.replace(/\s+#.*$/, '')) !== 'true') {
        fail('catalog.source_public must be true when set; leave it out otherwise');
      } else if (!/#.*https?:\/\//.test(v)) {
        fail('catalog.source_public needs a comment linking the evidence that the source is public');
      }
    }
    else if (section === 'catalog' && k === 'category') category = unquote(v);
    else if (section === 'catalog' && k === 'interface') iface = unquote(v);
    else if (section === 'update' && k === 'command') updateCommand = unquote(v);
    else if (section === 'update' && k === 'auto') updateAuto = unquote(v);
    else if (section === 'update' && k === 'stale_ignore') staleIgnore = unquote(v);
    else if (section === 'update' && k === 'review') updateReview = unquote(v);
    else if (section === 'update' && k === 'major_review') updateMajorReview = unquote(v);
    else if (section === 'policy') {
      if (k === 'proprietary') proprietary = unquote(v) === 'true';
      else if (k === 'dangerous_permissions') {
        const t = v.trim();
        if (t === '') inDanger = true;
        else if (t !== '[]') t.replace(/^\[|\]$/g, '').split(',').map(unquote).filter(Boolean).forEach((x) => dangerEntries.push({ permission: x, reason: null, legacy: true }));
      }
    } else if (section === 'upstream') {
      upstreamSeen = true;
      upstreamList = null;
      if (k === 'manifest') upstreamManifest = unquote(v);
      else if (k === 'accept_missing_permissions' || k === 'accept_extra_permissions') {
        fail(`upstream.${k} is gone: mark the finish-arg in the manifest with # FLATPARK_${k === 'accept_missing_permissions' ? 'DROP' : 'ADD'}: <reason> (docs/packagers/permissions.md)`);
      } else if (Object.prototype.hasOwnProperty.call(UPSTREAM_LISTS, k)) {
        const t = v.trim();
        if (t === '') upstreamList = k;
        else if (t !== '[]') fail(`upstream.${k} must be a block list or []`);
      } else fail(`upstream: unknown key ${k}`);
    }
  }
}

for (const e of dangerEntries) if (e.reason !== null) e.reason = unquote(e.reason.trim().replace(/\s+/g, ' '));

if (!manifestName) fail('descriptor missing build.manifest');

// build.shared: an extension no app owns (docs/packagers/extensions.md#shared-extensions).
const shared = sharedRaw === 'true';
if (sharedRaw !== null && sharedRaw !== 'true' && sharedRaw !== 'false') fail(`build.shared must be true or false, got: ${sharedRaw}`);
if (shared && extendsId) fail('build.shared and build.extends exclude each other: a shared extension has no parent');
// A shared extension is FlatPark's own, so it lives in FlatPark's namespace,
// never in that of an SDK, a vendor or another remote (org.freedesktop.Sdk.Extension.*
// is Flathub's: the same ref from two remotes clashes).
if (shared && appId && !appId.startsWith('org.flatpark.')) {
  fail(`build.shared: a shared extension's id has to start with org.flatpark., got: ${appId} (docs/packagers/extensions.md#shared-extensions)`);
}

// Opt-in drift check (scripts/update/check-upstream-manifests.mjs). A typo here would
// either point the sweep at the wrong file or hide a real permission change,
// so the shape is a gate rather than a warning.
if (upstreamSeen) {
  if (!upstreamManifest) fail('upstream.manifest is required when upstream: is set');
  else if (!/^[A-Za-z0-9._+/-]+\.(ya?ml|json)$/.test(upstreamManifest) || upstreamManifest.split('/').includes('..')) {
    fail(`upstream.manifest must be a relative .yml or .json path inside the upstream repo, got: ${upstreamManifest}`);
  }
  if (!/^https:\/\/github\.com\/[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(sourceUrl)) {
    fail('upstream: source_url must be an https://github.com/owner/repo URL');
  }
  for (const name of UPSTREAM_LISTS.accept_missing_modules.concat(UPSTREAM_LISTS.accept_extra_modules)) {
    if (!/^[A-Za-z0-9._+-]+$/.test(name)) fail(`upstream module name is not a plain name, got: ${name}`);
  }
}

// Upstream stars (site/src/lib/stars.mjs) come from source_url's repository
// unless catalog.stars_repo names another or opts out. A source_url that is a
// build or packaging repo (a third-party build, or a closed app packaged by
// someone else) would show that repo's handful of stars as the project's, so
// it has to say which repository counts.
if (starsRepo !== null && starsRepo !== 'none' && !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(starsRepo)) {
  fail(`catalog.stars_repo must be owner/name or none, got: ${starsRepo}`);
}
{
  const gh = /^https?:\/\/github\.com\/([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+)/.exec(sourceUrl);
  if (gh && starsRepo === null && !extendsId &&
      (gh[1].toLowerCase() === 'flathub' || /[-_.](release|releases|flatpak|build|builds|packaging)$/i.test(gh[2]))) {
    warn(`source_url ${gh[1]}/${gh[2]} looks like a build/packaging repo: set catalog.stars_repo to upstream's owner/name, or none (docs/packagers/basics.md)`);
  }
}

// developer: who publishes the app on the site (docs/packagers/basics.md).
// Person and organization apps group by GitHub username, company apps by the
// host of their official site; the app id and metainfo id are left alone.
let developer = null;
try {
  developer = parseDescriptor(file).developer ?? null;
} catch (e) {
  if (!(e instanceof DescriptorError)) throw e; // reported by the descriptor checks
}
if (developer !== null) {
  if (typeof developer !== 'object' || Array.isArray(developer)) {
    fail('developer must be a block with type, github, url and name');
  } else {
    for (const k of Object.keys(developer)) {
      if (!['type', 'github', 'url', 'name'].includes(k)) {
        fail(`developer: unknown key ${k} (known: type, github, url, name)`);
      }
    }
    const type = developer.type || '';
    const github = developer.github || '';
    const url = developer.url || '';
    if (!['person', 'organization', 'company'].includes(type)) {
      fail(`developer.type must be person, organization or company, got: ${type || 'none'}`);
    }
    if ((type === 'person' || type === 'organization') && !github) {
      fail(`developer.github is required for a ${type || 'person or organization'}`);
    }
    if (github && !/^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})$/.test(github)) {
      fail(`developer.github must be a GitHub username, got: ${github}`);
    }
    if (type === 'company' && !url) fail('developer.url is required for a company (its official https site)');
    if (url) {
      let ok = false;
      try {
        const u = new URL(url);
        ok = u.protocol === 'https:' && !!u.hostname;
      } catch { /* not a URL */ }
      if (!ok) fail(`developer.url must be an https URL, got: ${url}`);
    }
  }
}

// catalog.upstream_issues: upstream's own tracker, for the app page's
// "Upstream issues" row. The metainfo bugtracker stays FlatPark's prefilled
// form, so this is a second link, never a replacement.
// (docs/packagers/basics.md, "Support links")
if (upstreamIssues !== null) {
  const problem = upstreamIssuesProblem(upstreamIssues);
  if (problem) fail(`catalog.upstream_issues ${upstreamIssues}: ${problem} (docs/packagers/basics.md)`);
}

// The metainfo bugtracker is the "Report an issue" button in GNOME Software
// and KDE Discover, and the same prefilled FlatPark bug form as the site's
// button: every app's reports land in FlatPark's tracker first, whatever the
// licence, approval or build repository, and triage passes real app bugs on
// upstream. So it has to be exactly the form for this app id.
// (docs/packagers/basics.md, "Support links")
if (appId) {
  const expected = `https://github.com/flatpark/flatpark/issues/new?${new URLSearchParams({
    template: '1-bug.yml',
    title: `[Bug] ${appId}: `,
    app: appId,
  })}`;
  const dir = dirname(file);
  const mi = [`${appId}.metainfo.xml`, `${appId}.appdata.xml`].map((n) => join(dir, n)).find((p) => existsSync(p));
  if (mi) {
    const raw = (/<url\s+type="bugtracker"\s*>\s*([^<\s]+)\s*</.exec(readText(mi)) || [])[1] || null;
    const bt = raw && raw.replace(/&amp;/g, '&');
    if (!bt) fail(`metainfo has no <url type="bugtracker">: it must be ${expected.replace(/&/g, '&amp;')} (docs/packagers/basics.md)`);
    else if (bt !== expected) fail(`metainfo bugtracker ${bt}: it must be ${expected.replace(/&/g, '&amp;')} (docs/packagers/basics.md)`);
  }
}

// catalog.category picks the site section. A value outside the map (Flathub's
// "Productivity" label, a plural "Utilities") silently lands in Utilities.
if (category !== null && !Object.hasOwn(SECTION_MAP, category)) {
  const hint = category === 'Productivity' ? ' (Flathub shows Office as "Productivity"; use Office)' : '';
  fail(`catalog.category ${category} is not one the site knows${hint}; use one of: ${Object.keys(SECTION_MAP).join(', ')} (docs/packagers/basics.md)`);
}

// catalog.subcategories: slugs from SUBSECTIONS only, each once. An extension
// is listed with its parent, not in the sections, so it takes none. When every
// one belongs to another section the category is probably wrong; that stays a
// warning, since a few apps keep theirs on purpose (docs/packagers/categories.md).
{
  let subs = [];
  try {
    subs = parseDescriptor(file).subcategories;
  } catch (e) {
    if (!(e instanceof DescriptorError)) throw e; // reported by the descriptor checks
  }
  const docs = '(docs/packagers/categories.md)';
  const unknown = subs.filter((s) => !Object.hasOwn(SUBSECTIONS, s));
  if (unknown.length) fail(`catalog.subcategories ${unknown.join(', ')} not in the list ${docs}`);
  const dup = subs.filter((s, i) => subs.indexOf(s) !== i);
  if (dup.length) fail(`catalog.subcategories lists ${[...new Set(dup)].join(', ')} more than once`);
  if (subs.length && (extendsId || sharedRaw === 'true')) {
    fail(`catalog.subcategories on an extension: it is listed with ${extendsId || 'the apps that use it'}, not in the sections`);
  }
  const known = subs.filter((s) => Object.hasOwn(SUBSECTIONS, s));
  if (known.length && category !== null && known.every((s) => SUBSECTIONS[s] !== sectionFor(category))) {
    warn(`every catalog.subcategories entry belongs to another section than catalog.category ${category}; check the category ${docs}`);
  }
  // The .desktop's Categories= often names the subcategory already: Database
  // means a database client. A hint only, since upstream's categories can be
  // loose; an extension has no listing to hint at.
  const desktop = appId ? join(dirname(file), `${appId}.desktop`) : '';
  if (desktop && existsSync(desktop) && !extendsId && sharedRaw !== 'true') {
    const cats = (readFileSync(desktop, 'utf8').match(/^Categories\s*=\s*(.*)$/m)?.[1] ?? '').split(';').map((c) => c.trim());
    for (const c of cats) {
      const fits = DESKTOP_SUBSECTIONS[c];
      if (fits && !fits.some((s) => subs.includes(s))) {
        warn(`${appId}.desktop has Categories=${c}: catalog.subcategories probably wants ${fits.length > 1 ? `one of ${fits.join(', ')}` : fits[0]} ${docs}`);
      }
    }
  }
}

// catalog.interface says how the app is used, and the site shows it as the
// "CLI" or "Web UI" chip: gui (the default, a window), cli (typed at in a
// terminal) or web (a local server used through its browser page). The
// .desktop's Terminal=true can't tell cli from web, so a terminal launcher must
// say which; cli, or gui, against the launcher is a mistake either way.
// (docs/packagers/basics.md, docs/packagers/solutions/command-line-tools.md)
if (iface !== null && !['gui', 'cli', 'web'].includes(iface)) {
  fail(`catalog.interface must be gui, cli or web, got: ${iface}`);
}
if (appId) {
  const desktop = join(dirname(file), `${appId}.desktop`);
  const terminal = existsSync(desktop) && /^Terminal\s*=\s*true\s*$/im.test(readFileSync(desktop, 'utf8'));
  if (terminal && (iface === null || iface === 'gui')) {
    fail(`${appId}.desktop has Terminal=true: set catalog.interface to cli (a command-line tool) or web (a local server used in the browser)`);
  }
  if (iface === 'cli' && !terminal) {
    fail(`catalog.interface: cli needs Terminal=true in ${appId}.desktop`);
  }
}

// The catalog card and the app page render registry/<id>/<id>.svg|png, copied
// verbatim by gen-apps-json.sh. Any other filename is invisible to the site,
// which then falls back to the app's initials on a coloured square — so the
// naming convention is a gate, not a style note.
if (appId) {
  const iconDir = dirname(file);
  if (!['svg', 'png'].some((ext) => existsSync(join(iconDir, `${appId}.${ext}`)))) {
    fail(`missing catalog icon: expected ${appId}.svg or ${appId}.png next to the descriptor`);
  }
}

// update.command must be a simple relative script path (it runs in CI).
if (updateCommand && !/^\.\/[A-Za-z0-9._-]+$/.test(updateCommand)) {
  fail(`update.command must be a simple relative script path (e.g. ./resolve-update.sh), got: ${updateCommand}`);
}
// read-descriptor.mjs treats anything but `false` as on, so a typo would
// silently re-enable the sweep.
if (updateAuto !== null && updateAuto !== 'true' && updateAuto !== 'false') {
  fail(`update.auto must be true or false, got: ${updateAuto}`);
}
// update.review goes into the review PR's text as the reason the update waits;
// an empty one would hold every update back without saying why.
if (updateReview !== null && !updateReview.trim()) {
  fail('update.review needs the reason its updates wait for a tester, e.g. review: "bundles Debian libraries an update may outgrow"');
}
if (updateMajorReview !== null && updateMajorReview !== 'true' && updateMajorReview !== 'false') {
  fail(`update.major_review must be true or false, got: ${updateMajorReview}`);
}
// check-stale.mjs compiles it with `new RegExp`; a bad one would throw there
// and take the whole sweep's stale check down with it.
if (staleIgnore !== null) {
  try { new RegExp(staleIgnore); } catch (e) { fail(`update.stale_ignore is not a valid regex: ${e.message}`); }
}
// check-updates.sh runs it directly, so a missing exec bit only shows up as
// "Permission denied" in the nightly sweep.
if (updateCommand && /^\.\/[A-Za-z0-9._-]+$/.test(updateCommand)) {
  const script = join(dirname(file), updateCommand);
  if (existsSync(script) && !(statSync(script).mode & 0o111)) fail(`update.command is not executable: ${updateCommand} (git update-index --chmod=+x)`);
}

// --- manifest: finish-args, sources, build-commands
const dir = dirname(file);
const finishArgs = [];
const sources = []; // [{ type, keys }]
const buildCommands = [];
if (manifestName) {
  let manifestText = '';
  try {
    manifestText = readText(join(dir, manifestName));
  } catch {
    fail(`cannot read manifest ${manifestName}`);
  }
  if (manifestText) {
    // FLATPARK_DROP / FLATPARK_ADD mark finish-args that differ from
    // upstream's manifest on purpose (scripts/lib/manifest-directives.mjs).
    const directives = parseDirectives(manifestText);
    for (const e of directives.errors) fail(`${manifestName}: ${e}`);
    if ((directives.drop.length || directives.add.length) && !upstreamManifest) {
      fail(`${manifestName}: FLATPARK_DROP / FLATPARK_ADD compare with upstream's manifest; set upstream.manifest in flatpark.yml`);
    }
    let block = null; // 'finish' | 'build' | 'sources'
    let blockIndent = -1;
    let cur = null; // current source
    let curIndent = -1;
    let srcItemIndent = -1; // indent of a `- ` source item within the current sources block
    for (const raw of manifestText.split('\n')) {
      if (!raw.trim() || /^\s*#/.test(raw)) continue;
      const ind = indentOf(raw);
      const s = raw.trim();

      if (block !== null && ind <= blockIndent) { block = null; cur = null; srcItemIndent = -1; }

      const hdr = s.match(/^(finish-args|build-commands|sources):\s*(.*)$/);
      if (hdr && (hdr[2].trim() === '' || hdr[2].trim() === '[]')) {
        block = hdr[1] === 'finish-args' ? 'finish' : hdr[1] === 'build-commands' ? 'build' : 'sources';
        blockIndent = ind;
        cur = null;
        srcItemIndent = -1;
        continue;
      }

      if (block === 'finish' && s.startsWith('- ')) { finishArgs.push(unquote(uncomment(s.slice(2)))); continue; }
      if (block === 'build' && s.startsWith('- ')) { buildCommands.push(unquote(s.slice(2))); continue; }
      if (block === 'sources') {
        if (s.startsWith('- ')) {
          if (srcItemIndent === -1) srcItemIndent = ind;
          // Only a `- ` at the source-item indent starts a new source; a deeper
          // `- ` is a nested list value (e.g. a mirror-urls entry).
          if (ind === srcItemIndent) {
            cur = { type: '', keys: {} };
            curIndent = ind;
            sources.push(cur);
            const li = s.slice(2).match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
            if (li) {
              cur.keys[li[1]] = unquote(li[2]);
              if (li[1] === 'type') cur.type = unquote(li[2]);
            }
          }
          continue;
        }
        if (cur && ind > curIndent) {
          const kv = s.match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
          if (kv) {
            cur.keys[kv[1]] = unquote(kv[2]);
            if (kv[1] === 'type') cur.type = unquote(kv[2]);
          }
          continue;
        }
      }
    }
  }
}

// G1 — source pinning, per type.
const LOCAL = new Set(['file', 'script', 'patch', 'dir', 'shell']);
for (const src of sources) {
  const t = src.type;
  if (t === 'git') {
    if (!src.keys.commit) fail(`git source missing immutable commit (${src.keys.url || ''})`);
  } else if (t === 'archive') {
    if (!src.keys.sha256) fail(`archive source missing sha256 (${src.keys.url || ''})`);
  } else if (t === 'extra-data') {
    if (!src.keys.sha256) fail(`extra-data source missing sha256 (${src.keys.url || src.keys.filename || ''})`);
    if (!src.keys.size || src.keys.size === '0') fail(`extra-data source missing/zero size (${src.keys.url || src.keys.filename || ''})`);
  } else if (t === '' || !LOCAL.has(t)) {
    warn(`source type '${t || '?'}' not auto-verified — needs human review`);
  }
}

// Comment lines dropped, for scanning what a file actually does.
const codeOnly = (text) => text.split('\n').filter((l) => !/^\s*(#|\/\/|\*|\/\*)/.test(l)).join('\n');
// A command that creates /app/<path> (or ${FLATPAK_DEST}/<path>) itself:
// flatpak-builder doesn't make an extension point's directory, and bwrap can't
// mount onto a path missing from a read-only /app.
const makesDir = (text, path) => {
  const p = path.replace(/^\/+|\/+$/g, '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return new RegExp(`(^|[\\s;&|'"(])(mkdir|install\\s+(-\\S+\\s+)*-[A-Za-z]*d[A-Za-z0-9]*)\\s[^\\n]*?(/app|\\$\\{?FLATPAK_DEST\\}?)/${p}/?(?=$|[\\s;&|'")])`, 'm').test(codeOnly(text));
};

// An extension runs inside its parent's sandbox, on its parent's runtime, and
// the repo only holds what the ref carries: its payload has to be extra-data.
let own = { points: {} };
if (manifestName && existsSync(join(dirname(file), manifestName))) {
  own = readManifestHead(readText(join(dirname(file), manifestName)));
}
const payloadOnly = () => {
  if (finishArgs.length) fail("an extension has no finish-args: it runs with its parent's");
  if (!sources.some((s) => s.type === 'extra-data')) fail('an extension carries its payload as extra-data');
  for (const s of sources) {
    if (s.type === 'archive' || s.type === 'git') fail(`an extension can't build from a ${s.type} source: only extra-data keeps it out of the repo`);
  }
};
if (manifestName && existsSync(join(dirname(file), manifestName))) {
  if (own['build-extension'] === 'true' && !extendsId && !shared) fail('build-extension: true needs build.extends (or build.shared) in the descriptor');
  if (extendsId && !shared) {
    const parentDir = join(dirname(file), '..', extendsId);
    const parentManifest = existsSync(join(parentDir, 'flatpark.yml'))
      ? readText(join(parentDir, 'flatpark.yml')).match(/^\s+manifest:\s*(\S+)\s*$/m)?.[1]
      : '';
    if (!parentManifest || !existsSync(join(parentDir, parentManifest))) {
      fail(`build.extends: ${extendsId} is not in the registry`);
    } else {
      const parent = readManifestHead(readText(join(parentDir, parentManifest)));
      const declared = Object.entries(parent.points).some(([point, keys]) =>
        appId === point || (keys.subdirectories === 'true' && appId.startsWith(`${point}.`)));
      if (!declared) fail(`build.extends: ${extendsId} declares no extension point for ${appId}`);
      if (own['build-extension'] !== 'true') fail('build.extends needs build-extension: true in the manifest');
      if (own.runtime !== extendsId) fail(`build.extends: the manifest's runtime must be ${extendsId}`);
      payloadOnly();
      const sdkVersion = (own.sdk || '').split('//')[1];
      if (sdkVersion !== parent['runtime-version']) {
        fail(`build.extends: sdk version ${sdkVersion} differs from ${extendsId}'s runtime ${parent['runtime-version']}`);
      }
      // build.arches as read-descriptor.mjs resolves it (x86_64 when silent).
      // A descriptor it rejects fails on its own elsewhere.
      const archesOf = (descriptor) => {
        try {
          const out = execFileSync(process.execPath, [fileURLToPath(new URL('./read-descriptor.mjs', import.meta.url)), descriptor],
            { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
          return (out.match(/^_FP_ARCHES='([^']*)'/m)?.[1] ?? '').split(' ').filter(Boolean);
        } catch {
          return null;
        }
      };
      const ownArches = archesOf(file);
      const parentArches = archesOf(join(parentDir, 'flatpark.yml'));
      const missing = ownArches && parentArches ? ownArches.filter((a) => !parentArches.includes(a)) : [];
      if (missing.length) fail(`build.arches: ${extendsId} is not built for ${missing.join(', ')}`);
    }
  } else if (shared) {
    // No app owns the extension point, but flatpak-builder only builds an
    // extension against an installed ref that declares it: the stand-in kept
    // next to the descriptor, which build-app.sh installs for the build and
    // never publishes. Its runtime becomes [ExtensionOf] runtime=, the one
    // apply_extra runs on, so it is held to what a parent would be.
    const standInId = `${appId}.BuildParent`;
    const standInFile = `${standInId}.yml`;
    if (own['build-extension'] !== 'true') fail('build.shared needs build-extension: true in the manifest');
    if (!existsSync(join(dir, standInFile))) {
      fail(`build.shared: the stand-in ${standInFile} is missing next to the descriptor`);
    } else {
      const standInText = readText(join(dir, standInFile));
      const standIn = readManifestHead(standInText);
      if (standIn.id !== standInId) fail(`build.shared: ${standInFile} must have app-id ${standInId}, got: ${standIn.id || 'none'}`);
      if (own.runtime !== standInId) fail(`build.shared: the manifest's runtime must be the stand-in ${standInId}`);
      const standInBranch = standIn.branch || 'master';
      if ((own['runtime-version'] || '') !== standInBranch) {
        fail(`build.shared: the manifest's runtime-version must be ${standInBranch}, the stand-in's branch`);
      }
      if (!standIn.runtime || !standIn['runtime-version']) {
        fail(`build.shared: ${standInFile} names no runtime and runtime-version, which apply_extra runs on`);
      }
      const point = standIn.points[appId];
      if (!point) {
        fail(`build.shared: ${standInFile} declares no extension point ${appId}`);
      } else {
        const branch = own.branch || buildBranch;
        if (point.version !== undefined && point.version !== branch) {
          fail(`build.shared: ${standInFile} declares ${appId} with version ${point.version}, but the extension's branch is ${branch || 'unset'}`);
        }
        if (!point.directory) fail(`build.shared: ${standInFile} declares ${appId} with no directory`);
        else if (!makesDir(standInText, point.directory)) {
          fail(`build.shared: ${standInFile} has to mkdir -p /app/${point.directory}: flatpak-builder doesn't create an extension point's directory`);
        }
      }
      const sdkVersion = (own.sdk || '').split('//')[1];
      if (sdkVersion !== standIn['runtime-version']) {
        fail(`build.shared: sdk version ${sdkVersion} differs from the stand-in's runtime ${standIn['runtime-version']}`);
      }
      // The stand-in's id must never be a registry entry: that one would be
      // built and published.
      if (existsSync(join(dir, '..', standInId, 'flatpark.yml'))) {
        fail(`build.shared: ${standInId} is a registry entry; a stand-in is never published`);
      }
    }
    payloadOnly();
  }
}

// G2 — high-risk permissions (scripts/lib/permission-levels.mjs): everything the
// site shows in red and the designated broad amber filesystem grants are
// declared in policy.dangerous_permissions, each with a reason the site shows next to
// the permission (docs/packagers/permissions.md#declaring-high-risk-permissions).
// A declared escape still warns, so a maintainer reviews it.
const REASON_DOC = 'docs/packagers/permissions.md#declaring-high-risk-permissions';
const declared = new Set(dangerEntries.map((e) => baseFs(e.permission)));
for (const e of dangerEntries) {
  if (!e.permission) { fail('policy.dangerous_permissions: an entry has no permission'); continue; }
  if (e.legacy) fail(`policy.dangerous_permissions: ${e.permission} has no reason; write it as "- permission: ${e.permission}" with a "reason:" (${REASON_DOC})`);
  else if (!e.reason) fail(`policy.dangerous_permissions: ${e.permission} has no reason (${REASON_DOC})`);
  if (manifestName && !finishArgs.some((fa) => baseFs(fa) === baseFs(e.permission))) {
    fail(`policy.dangerous_permissions: ${e.permission} is not in the manifest's finish-args`);
  }
}
for (const fa of finishArgs) {
  const base = baseFs(fa);
  if (isEscape(fa)) {
    // A declared escape permission is an explicit, reviewed exemption: downgrade
    // the hard fail to a warning so it stays visible without blocking the gate.
    if (declared.has(base)) warn(`sandbox-escape permission ${fa} (declared in policy.dangerous_permissions)`);
    else fail(`sandbox-escape permission: ${fa}`);
  } else if (needsDeclaration(fa) && !declared.has(base)) {
    fail(`dangerous permission ${fa} not declared in policy.dangerous_permissions (${REASON_DOC})`);
  }
}

// G3 — runtime fetch-and-exec (warn only; vendor self-updaters surface here too).
const FETCH = [/\bnpm install\b/, /\bpip install\b/, /\bpip3 install\b/, /curl[^\n]*\|\s*sh\b/, /wget[^\n]*\|\s*sh\b/];
const scan = [...buildCommands];
try {
  for (const f of readdirSync(dir)) {
    if (/\.sh$/.test(f) || /wrapper$/.test(f)) {
      try { scan.push(readText(join(dir, f))); } catch { /* ignore */ }
    }
  }
} catch { /* ignore */ }
for (const text of scan) {
  for (const re of FETCH) {
    if (re.test(text)) { warn(`possible runtime fetch-and-exec: ${text.trim().split('\n')[0].slice(0, 80)}`); break; }
  }
}

// G6 — packaging transparency (shown on the site as the packaging level). What
// the scripts plainly do must be declared under `packaging:`, and an
// open-source app may not modify the vendor's build at all.
// What the package's own files run: the manifest, wrappers, scripts and
// sources, without comments, the descriptor, the resolver and display files.
let code = '';
let hasC = false;
try {
  for (const f of readdirSync(dir)) {
    if (/\.(xml|png|svg|desktop|md)$/.test(f) || f === 'flatpark.yml' || f === 'resolve-update.sh') continue;
    if (/\.c$/.test(f)) hasC = true;
    try { code += '\n' + codeOnly(readText(join(dir, f))); } catch { /* ignore */ }
  }
} catch { /* ignore */ }
const PACKAGING_KINDS = new Set([
  'support-files', 'seeded-config', 'injected-code', 'file-change', 'runtime-install', 'host-command', 'sandbox-off',
]);
for (const k of packagingKinds) if (!PACKAGING_KINDS.has(k)) fail(`packaging: unknown kind "${k}"`);
{
  const declared = new Set(packagingKinds);
  const need = (kind, why) => {
    if (!declared.has(kind)) fail(`packaging: ${why}, but packaging: declares no "${kind}" entry`);
  };
  if (hasC || /(^|[\s;"'])(export\s+)?(ZYPAK_)?LD_PRELOAD=|--env=LD_PRELOAD=/m.test(code)) {
    need('injected-code', 'a C module or an LD_PRELOAD puts code into the app process');
  }
  if (finishArgs.includes('--talk-name=org.freedesktop.Flatpak') || /\bflatpak-spawn\b/.test(code)) {
    need('host-command', 'the app can run host commands (org.freedesktop.Flatpak / flatpak-spawn)');
  }
  if (/--no-sandbox\b|WEBKIT_DISABLE_SANDBOX/.test(code)) {
    need('sandbox-off', "the app's own sandbox is turned off (--no-sandbox / WEBKIT_DISABLE_SANDBOX)");
  }
  if (proprietary === false) {
    for (const k of ['injected-code', 'file-change', 'runtime-install']) {
      if (declared.has(k)) fail(`packaging: "${k}" is not allowed for an open-source app (it ships unmodified; the fix belongs upstream)`);
    }
  }
}

// G6b — a fixed environment value belongs in finish-args (--env=NAME=value), not
// in a launcher script: there `export` runs after `flatpak override --env` and
// `flatpak run --env` and overwrites them, so a user can't change it, and it
// can't be seen without reading the script (docs/packagers/basics.md#environment-variables-go-in-the-manifest).
// Values built from other variables, PATH-style lists and anything inside an
// if/case stay in the script; only top-level literal assignments are checked.
// An extension (build.extends or build.shared) has no finish-args, so its
// scripts are where its environment is set.
if (!extendsId && !shared) {
  const LIST_VARS = new Set(['PATH', 'LD_LIBRARY_PATH', 'LD_PRELOAD']);
  try {
    for (const f of readdirSync(dir)) {
      if (/\.(xml|png|svg|desktop|md|ya?ml|json|c|cjs|js|py)$/.test(f) || f === 'apply_extra.sh' || f === 'resolve-update.sh') continue;
      let text;
      try { text = readText(join(dir, f)); } catch { continue; }
      if (!text.startsWith('#!')) continue;
      text.split('\n').forEach((line, i) => {
        const m = /^export ([A-Za-z_]\w*)=(.*)$/.exec(line);
        if (!m || LIST_VARS.has(m[1])) return;
        let v = m[2].trim();
        if (v.length >= 2 && v[0] === v.at(-1) && `"'`.includes(v[0])) v = v.slice(1, -1);
        const dflt = new RegExp(`^\\$\\{${m[1]}:?-([^}$\`]*)\\}$`).exec(v);
        if (dflt || !/[$`\\]/.test(v)) {
          fail(`${f}:${i + 1}: ${m[1]} has a fixed value; set it in finish-args as --env=${m[1]}=${dflt ? dflt[1] : v} (docs/packagers/basics.md#environment-variables-go-in-the-manifest)`);
        }
      });
    }
  } catch { /* ignore */ }
}

// G8 — org.flatpark.Mise gives an app its own mise. It is the same shared
// extension point in every app that uses it, and its bin/mise has to come
// first in PATH: mise's shims are symlinks to the mise they were made by, so
// every tool call then goes through the wrapper the extension ships
// (docs/packagers/toolchains.md). The user switches it off by overriding
// PATH, so it is set in finish-args, not in a launcher.
if (appId && appId !== MISE_ID) {
  const point = own.points[MISE_ID];
  const path = pathArg(finishArgs);
  const mentioned = path !== null && path.includes(`/app/${MISE_DIRECTORY}`);
  if (point || mentioned) {
    const why = `${appId} uses mise`;
    if (!point) {
      fail(`${why}, but its manifest doesn't declare ${MISE_ID} under add-extensions: use the shared extension, don't bundle it (${MISE_DOCS})`);
    } else {
      if (point.version !== MISE_VERSION) {
        fail(`add-extensions: ${MISE_ID} needs version: '${MISE_VERSION}' (the extension's branch), got: ${point.version ?? 'none'}`);
      }
      if (point.directory !== MISE_DIRECTORY) {
        fail(`add-extensions: ${MISE_ID} needs directory: ${MISE_DIRECTORY}, got: ${point.directory ?? 'none'}`);
      }
      if (point.autodelete === 'true') {
        fail(`add-extensions: ${MISE_ID} can't have autodelete: true: uninstalling this app would delete it under every other app using it`);
      }
      if (point['no-autodownload'] === 'true') {
        fail(`add-extensions: ${MISE_ID} can't have no-autodownload: true: it has to install with the app`);
      }
      if (!makesDir(code, MISE_DIRECTORY)) {
        fail(`${why}: a build command has to mkdir -p /app/${MISE_DIRECTORY}, or the app can't start (bwrap can't mount the extension on a missing directory)`);
      }
      const problem = misePathProblem(path);
      if (problem) fail(`${why}: ${problem} (${MISE_DOCS})`);
    }
  }
}

for (const w of warns) process.stderr.write(`WARN: ${w}\n`);
for (const f of fails) process.stderr.write(`FAIL: ${f}\n`);
process.exit(fails.length ? 1 : 0);
