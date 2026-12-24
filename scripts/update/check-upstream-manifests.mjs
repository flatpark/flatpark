#!/usr/bin/env node
// Compare a package's Flatpak manifest with the upstream manifest it names.
//
// The pin sweep rewrites only the download. Finish-args and modules stay as
// they were the day the package was written, which is how a printing fix in
// upstream's own Flatpak never reached the FlatPark package. This check
// fetches the upstream file from source_url's default branch and reports the
// difference. It never edits a manifest.
//
//   node scripts/update/check-upstream-manifests.mjs [--registry DIR] [--app ID]
//        [--upstream-file PATH] [--filter-file PATH] [--alert]
//
// A finish-arg the package leaves out or adds on purpose is marked in its own
// manifest with FLATPARK_DROP / FLATPARK_ADD (scripts/lib/manifest-directives.mjs),
// next to the finish-args, with a comment saying why. A directive upstream no
// longer needs (it stopped granting the dropped argument, or now grants the
// added one) is reported as stale, so the explanations do not outlive the
// difference.
//
// config/upstream-manifest-filter.yml lists permissions maintainers decided
// never to follow upstream on (a sandbox escape, the whole home directory),
// for every package or for app-id globs, so each package does not repeat them
// in its own manifest. --filter-file points elsewhere; the tests use it.
//
// Exit 1 when a checked app differs or its upstream file could not be read.
// With --alert the same findings are written to ci-alert issues (one per app,
// refreshed every run, closed when the manifests agree) and the exit status
// stays 0, so a pin refresh can still merge. --upstream-file skips the
// network and requires --app; the tests use it.
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseDirectives } from '../lib/manifest-directives.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');

// A trailing `# comment` is not part of the value, as in YAML: upstreams
// annotate finish-args that way (`- --share=network  # IMAP/SMTP`).
function unquote(v) {
  v = v.trim();
  const c = v[0];
  if (c === '"' || c === "'") {
    const end = v.indexOf(c, 1);
    if (end > 0) return v.slice(1, end);
  }
  v = v.replace(/\s+#.*$/, '');
  if (v === '' || v === '~' || v === 'null') return '';
  return v;
}

function indentOf(line) {
  return line.length - line.trimStart().length;
}

// The descriptor schema is ours and small. Pull out the fields this check
// needs; everything else is ignored, the same way read-descriptor.mjs works.
function parseDescriptor(text) {
  const d = {
    sourceUrl: '',
    manifest: '',
    upstreamManifest: '',
    acceptMissingModules: [],
    acceptExtraModules: [],
  };
  const lists = {
    accept_missing_modules: d.acceptMissingModules,
    accept_extra_modules: d.acceptExtraModules,
  };
  let section = null;
  let list = null;
  for (const raw of text.split('\n')) {
    const line = raw.replace(/\r$/, '');
    if (!line.trim() || /^\s*#/.test(line)) continue;
    const indent = indentOf(line);
    const s = line.trim();
    if (indent === 0) {
      list = null;
      const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
      if (m && m[1] === 'source_url' && m[2] !== '') d.sourceUrl = unquote(m[2]);
      section = m && m[2] === '' ? m[1] : null;
      continue;
    }
    if (s.startsWith('- ')) {
      if (list) list.push(unquote(s.slice(2)));
      continue;
    }
    const m = s.match(/^([A-Za-z0-9_]+):\s*(.*)$/);
    if (!m) continue;
    const [, k, v] = m;
    if (section === 'build' && k === 'manifest') d.manifest = unquote(v);
    else if (section === 'upstream') {
      list = null;
      if (k === 'manifest') d.upstreamManifest = unquote(v);
      else if (lists[k] && v.trim() === '') list = lists[k];
    }
  }
  return d;
}

// finish-args, plus each module's name, the source types it uses, and the
// archive/git URLs those sources pin. Enough to see a new permission, a new
// helper module, or a helper's tarball moving. Not a general YAML parser:
// Flatpak manifests in this check are block lists of scalars and maps.
// An upstream .json manifest goes through parseJsonManifest instead.
function parseManifest(text) {
  const finish = [];
  const modules = [];
  let inFinish = false;
  let finishIndent = null;
  let inModules = false;
  let modulesIndent = null;
  let module = null;
  let sourceType = null;

  function closeModule() {
    if (module && module.name) modules.push(module);
    module = null;
    sourceType = null;
  }

  for (const raw of text.split('\n')) {
    const line = raw.replace(/\r$/, '');
    if (!line.trim() || /^\s*#/.test(line)) continue;
    const indent = indentOf(line);
    const s = line.trim();

    if (indent === 0) {
      if (inModules) closeModule();
      inFinish = false;
      inModules = false;
      finishIndent = null;
      modulesIndent = null;
      const m = s.match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
      if (m && m[2] === '' && m[1] === 'finish-args') inFinish = true;
      else if (m && m[2] === '' && m[1] === 'modules') inModules = true;
      continue;
    }

    if (inFinish) {
      if (finishIndent === null) finishIndent = indent;
      if (indent < finishIndent) inFinish = false;
      else if (indent === finishIndent && s.startsWith('- ')) finish.push(unquote(s.slice(2)));
      if (inFinish) continue;
    }

    if (inModules) {
      if (modulesIndent === null) modulesIndent = indent;
      if (indent < modulesIndent) {
        closeModule();
        inModules = false;
      } else if (indent === modulesIndent && s.startsWith('- ')) {
        closeModule();
        const rest = s.slice(2);
        const named = rest.match(/^name:\s*(.*)$/);
        module = {
          name: named ? unquote(named[1]) : moduleRef(unquote(rest)),
          types: new Set(),
          urls: [],
        };
        continue;
      } else if (module) {
        if (s.startsWith('- ')) {
          sourceType = null;
          const typed = s.slice(2).match(/^type:\s*(.*)$/);
          if (typed) module.types.add(unquote(typed[1])), sourceType = unquote(typed[1]);
        } else {
          const typed = s.match(/^type:\s*(.*)$/);
          if (typed) module.types.add(unquote(typed[1])), sourceType = unquote(typed[1]);
          const named = s.match(/^name:\s*(.*)$/);
          if (named && !module.name) module.name = unquote(named[1]);
          const url = s.match(/^url:\s*(.*)$/);
          if (url && (sourceType === 'archive' || sourceType === 'git')) module.urls.push(unquote(url[1]));
        }
        continue;
      }
    }
  }
  if (inModules) closeModule();
  return { finish, modules };
}

// Upstreams that keep a .json manifest (the GNOME Builder default) get the
// same fields. flatpak-builder reads JSON with comments, so whole-line `//`
// comments and `/* */` blocks are dropped first; a `//` inside a string, such
// as a URL, is left alone.
function stripJsonComments(text) {
  let out = '';
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inString) {
      out += c;
      if (c === '\\') out += text[++i] ?? '';
      else if (c === '"') inString = false;
    } else if (c === '"') {
      inString = true;
      out += c;
    } else if (c === '/' && text[i + 1] === '/') {
      while (i < text.length && text[i] !== '\n') i++;
      out += '\n';
    } else if (c === '/' && text[i + 1] === '*') {
      i = text.indexOf('*/', i + 2);
      if (i < 0) break;
      i++;
    } else out += c;
  }
  return out;
}

function parseJsonManifest(text) {
  const doc = JSON.parse(stripJsonComments(text));
  const finish = Array.isArray(doc['finish-args']) ? doc['finish-args'].map(String) : [];
  const modules = [];
  for (const entry of Array.isArray(doc.modules) ? doc.modules : []) {
    if (typeof entry === 'string') {
      modules.push({ name: moduleRef(entry), types: new Set(), urls: [] });
      continue;
    }
    if (!entry || !entry.name) continue;
    const mod = { name: String(entry.name), types: new Set(), urls: [] };
    for (const src of Array.isArray(entry.sources) ? entry.sources : []) {
      if (!src || typeof src !== 'object') continue;
      if (src.type) mod.types.add(String(src.type));
      if ((src.type === 'archive' || src.type === 'git') && src.url) mod.urls.push(String(src.url));
    }
    modules.push(mod);
  }
  return { finish, modules };
}

function parseAnyManifest(text) {
  return text.trimStart().startsWith('{') ? parseJsonManifest(text) : parseManifest(text);
}

// config/upstream-manifest-filter.yml:
//
//   missing_permissions:      # upstream grants it, FlatPark does not
//     - permission: --talk-name=org.freedesktop.Flatpak
//       apps: [ai.storyteller.*, ai.artcraft.*]   # optional; every app if absent
//     - permission: --env=*   # `*` matches any text, as in apps
//   extra_permissions: []     # FlatPark grants it, upstream does not
//
// A comment above each entry says why. Same small-YAML approach as the
// descriptor: only these keys are read.
function parseFilter(text) {
  const rules = { missing: [], extra: [] };
  const keys = { missing_permissions: 'missing', extra_permissions: 'extra' };
  let list = null;
  let rule = null;
  let inApps = false;
  for (const raw of text.split('\n')) {
    const line = raw.replace(/\r$/, '');
    if (!line.trim() || /^\s*#/.test(line)) continue;
    const indent = indentOf(line);
    const s = line.trim();
    if (indent === 0) {
      const m = s.match(/^([A-Za-z0-9_]+):/);
      list = m && keys[m[1]] ? rules[keys[m[1]]] : null;
      rule = null;
      inApps = false;
      continue;
    }
    if (!list) continue;
    const item = s.match(/^-\s+permission:\s*(.*)$/);
    if (item) {
      rule = { permission: unquote(item[1]), apps: [] };
      list.push(rule);
      inApps = false;
      continue;
    }
    if (!rule) continue;
    const apps = s.match(/^apps:\s*(.*)$/);
    if (apps) {
      const v = apps[1].replace(/\s+#.*$/, '').trim();
      if (v.startsWith('[')) rule.apps = v.replace(/^\[|\]$/g, '').split(',').map(unquote).filter(Boolean);
      inApps = v === '';
      continue;
    }
    if (inApps && s.startsWith('- ')) rule.apps.push(unquote(s.slice(2)));
  }
  return rules;
}

function globMatch(glob, id) {
  const re = new RegExp(`^${glob.split('*').map((part) => part.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*')}$`);
  return re.test(id);
}

function filteredBy(rules, id) {
  return rules
    .filter((rule) => !rule.apps.length || rule.apps.some((glob) => globMatch(glob, id)))
    .map((rule) => rule.permission);
}

// A module given as a file to include (`- shared-modules/glu/glu-9.json`) is
// known by that file's name, `glu-9`, so an accept list can name it plainly.
function moduleRef(name) {
  return name.replace(/^.*\//, '').replace(/\.(json|ya?ml)$/, '');
}

// An accepted entry with `*` is a glob over the whole finish-arg, so one
// filter rule (`--env=*`) can cover a kind of finish-arg rather than a value.
function without(items, gone) {
  const skip = new Set(gone.filter((g) => !g.includes('*')));
  const globs = gone.filter((g) => g.includes('*'));
  return items.filter((item) => !skip.has(item) && !globs.some((glob) => globMatch(glob, item)));
}

function diffLists(ours, upstream, acceptMissing, acceptExtra) {
  const oursSet = new Set(ours);
  const upstreamSet = new Set(upstream);
  return {
    missing: without(upstream.filter((item) => !oursSet.has(item)), acceptMissing),
    extra: without(ours.filter((item) => !upstreamSet.has(item)), acceptExtra),
  };
}

function urlsOf(mod) {
  return [...new Set(mod.urls)].sort();
}

// The app module itself is a dir or an extra-data tarball, so its URLs are a
// different kind of pin and move on every release. A helper such as
// cups-client is an archive on both sides; that URL is the thing to watch.
function skipSourceCompare(ours, upstream) {
  return ours.types.has('dir') || ours.types.has('extra-data')
    || upstream.types.has('dir') || upstream.types.has('extra-data');
}

function sourceChanges(ours, upstream) {
  const oursByName = new Map(ours.map((mod) => [mod.name, mod]));
  const changes = [];
  for (const up of upstream) {
    const here = oursByName.get(up.name);
    if (!here || skipSourceCompare(here, up)) continue;
    const a = urlsOf(here);
    const b = urlsOf(up);
    if (a.join('\n') !== b.join('\n')) changes.push({ module: up.name, ours: a, upstream: b });
  }
  return changes;
}

function githubContentsUrl(sourceUrl, manifestPath) {
  const m = sourceUrl.match(/^https:\/\/github\.com\/([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+)$/);
  if (!m) return null;
  return `https://api.github.com/repos/${m[1]}/${m[2]}/contents/${manifestPath}`;
}

async function fetchText(url) {
  const headers = {
    Accept: 'application/vnd.github.raw',
    'User-Agent': 'flatpark-upstream-manifest',
  };
  if (process.env.GITHUB_TOKEN) headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
  const res = await fetch(url, { headers });
  if (!res.ok) throw new Error(`HTTP ${res.status} for ${url}`);
  return res.text();
}

function emptyApp(id) {
  return {
    id,
    error: '',
    missingPermissions: [],
    extraPermissions: [],
    missingModules: [],
    extraModules: [],
    sourceChanges: [],
    staleDirectives: [],
  };
}

function drifted(app) {
  return Boolean(app.error)
    || app.missingPermissions.length
    || app.extraPermissions.length
    || app.missingModules.length
    || app.extraModules.length
    || app.sourceChanges.length
    || app.staleDirectives.length;
}

function lines(title, items) {
  if (!items.length) return '';
  return `**${title}**\n\n${items.map((item) => `- \`${item}\``).join('\n')}\n\n`;
}

function alertBody(app, descriptor) {
  if (app.error) {
    return [
      `The update sweep could not read the upstream Flatpak manifest for \`${app.id}\`, so a permission change there would ship unnoticed.`,
      '',
      `\`${descriptor.upstreamManifest}\` in ${descriptor.sourceUrl}`,
      '',
      '```',
      app.error,
      '```',
      '',
      'The pin refresh does not copy permissions or modules, and this check does not edit the package. This issue closes itself once the file can be read and the manifests agree.',
    ].join('\n');
  }
  const sources = app.sourceChanges.map((change) => {
    const ours = change.ours.length ? change.ours.join(', ') : '(none)';
    const upstream = change.upstream.length ? change.upstream.join(', ') : '(none)';
    return `\`${change.module}\`: ours \`${ours}\`, upstream \`${upstream}\``;
  });
  return [
    `Upstream's Flatpak manifest for \`${app.id}\` no longer matches this package. The pin refresh does not copy permissions or modules; someone decides in a pull request.`,
    '',
    `\`${descriptor.upstreamManifest}\` in ${descriptor.sourceUrl}`,
    '',
    lines('Upstream grants permissions this package does not', app.missingPermissions),
    lines('Upstream builds modules this package does not', app.missingModules),
    lines('A shared module pins a different archive', sources),
    lines('This package grants permissions upstream does not', app.extraPermissions),
    lines('This package builds modules upstream does not', app.extraModules),
    lines('FLATPARK_ directives upstream no longer needs: delete them', app.staleDirectives),
    'A permission on its own may not be enough: the WordCraft print dialog needed `lpstat` and `lp` as well as the CUPS socket, and those tools are a module. Add the tool with the permission, or keep the difference on purpose: a permission with `# FLATPARK_DROP: --arg` or `# FLATPARK_ADD: --arg` in the package manifest\'s finish-args followed by a comment saying why, a module in `upstream:` in `flatpark.yml`. A permission FlatPark never follows upstream on, for a whole family of packages or every one, goes in `config/upstream-manifest-filter.yml` instead.',
    '',
    'This issue closes itself once the manifests agree.',
  ].join('\n');
}

function writeText(apps) {
  if (!apps.length) {
    process.stdout.write('no package names an upstream manifest\n');
    return;
  }
  for (const app of apps) {
    if (!drifted(app)) {
      process.stdout.write(`ok ${app.id}\n`);
      continue;
    }
    process.stdout.write(`drift ${app.id}\n`);
    if (app.error) process.stdout.write(`  error ${app.error}\n`);
    for (const item of app.missingPermissions) process.stdout.write(`  missing-permission ${item}\n`);
    for (const item of app.extraPermissions) process.stdout.write(`  extra-permission ${item}\n`);
    for (const item of app.missingModules) process.stdout.write(`  missing-module ${item}\n`);
    for (const item of app.extraModules) process.stdout.write(`  extra-module ${item}\n`);
    for (const item of app.staleDirectives) process.stdout.write(`  stale-directive ${item}\n`);
    for (const change of app.sourceChanges) {
      process.stdout.write(`  module-source ${change.module}\n`);
      process.stdout.write(`    ours ${change.ours.join(' ') || '(none)'}\n`);
      process.stdout.write(`    upstream ${change.upstream.join(' ') || '(none)'}\n`);
    }
  }
}

function runAlert(command, key, title, body) {
  const script = join(ROOT, 'scripts/ci/alert.sh');
  const result = spawnSync('bash', [script, command, key, title], {
    input: body,
    encoding: 'utf8',
  });
  if (result.status !== 0) {
    process.stderr.write(result.stderr || result.stdout || `${command} ${key} failed\n`);
    return false;
  }
  return true;
}

function parseArgs(argv) {
  const opts = {
    registry: join(ROOT, 'registry'),
    app: '',
    upstreamFile: '',
    filterFile: join(ROOT, 'config/upstream-manifest-filter.yml'),
    alert: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--alert') opts.alert = true;
    else if (arg === '--registry') opts.registry = argv[++i];
    else if (arg === '--app') opts.app = argv[++i];
    else if (arg === '--upstream-file') opts.upstreamFile = argv[++i];
    else if (arg === '--filter-file') opts.filterFile = argv[++i];
    else {
      process.stderr.write(`unknown argument: ${arg}\n`);
      process.exit(2);
    }
  }
  if (opts.upstreamFile && !opts.app) {
    process.stderr.write('--upstream-file requires --app\n');
    process.exit(2);
  }
  if (!opts.registry) {
    process.stderr.write('missing registry path\n');
    process.exit(2);
  }
  return opts;
}

const opts = parseArgs(process.argv.slice(2));
const filter = opts.filterFile && existsSync(opts.filterFile)
  ? parseFilter(readFileSync(opts.filterFile, 'utf8'))
  : { missing: [], extra: [] };
const ids = readdirSync(opts.registry, { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => entry.name)
  .filter((id) => !opts.app || id === opts.app)
  .sort();

const checked = [];
for (const id of ids) {
  const descriptorPath = join(opts.registry, id, 'flatpark.yml');
  if (!existsSync(descriptorPath)) continue;
  const descriptor = parseDescriptor(readFileSync(descriptorPath, 'utf8'));
  if (!descriptor.upstreamManifest) continue;

  const app = emptyApp(id);
  const oursPath = join(opts.registry, id, descriptor.manifest);
  let oursText = '';
  let upstreamText = '';
  try {
    if (!descriptor.manifest || !existsSync(oursPath)) throw new Error(`package manifest not found: ${descriptor.manifest || '(missing build.manifest)'}`);
    oursText = readFileSync(oursPath, 'utf8');
    if (opts.upstreamFile) upstreamText = readFileSync(opts.upstreamFile, 'utf8');
    else {
      const url = githubContentsUrl(descriptor.sourceUrl, descriptor.upstreamManifest);
      if (!url) throw new Error(`source_url is not a github.com repository: ${descriptor.sourceUrl}`);
      upstreamText = await fetchText(url);
    }
  } catch (error) {
    app.error = error.message || String(error);
    checked.push({ app, descriptor });
    continue;
  }

  const ours = parseManifest(oursText);
  const directives = parseDirectives(oursText);
  if (directives.errors.length) {
    app.error = `FLATPARK_ directives in ${descriptor.manifest}: ${directives.errors.join('; ')}`;
    checked.push({ app, descriptor });
    continue;
  }
  let upstream;
  try {
    upstream = parseAnyManifest(upstreamText);
  } catch (error) {
    app.error = `upstream manifest is not valid JSON: ${error.message || error}`;
    checked.push({ app, descriptor });
    continue;
  }
  if (!upstream.finish.length && !upstream.modules.length) {
    app.error = 'upstream manifest has no finish-args and no modules';
    checked.push({ app, descriptor });
    continue;
  }
  const permissions = diffLists(
    ours.finish,
    upstream.finish,
    [...directives.drop, ...filteredBy(filter.missing, id)],
    [...directives.add, ...filteredBy(filter.extra, id)],
  );
  const upstreamFinish = new Set(upstream.finish);
  app.staleDirectives = [
    ...directives.drop.filter((arg) => !upstreamFinish.has(arg)).map((arg) => `FLATPARK_DROP: ${arg}`),
    ...directives.add.filter((arg) => upstreamFinish.has(arg)).map((arg) => `FLATPARK_ADD: ${arg}`),
  ];
  const modules = diffLists(
    ours.modules.map((mod) => mod.name),
    upstream.modules.map((mod) => mod.name),
    descriptor.acceptMissingModules,
    descriptor.acceptExtraModules,
  );
  app.missingPermissions = permissions.missing;
  app.extraPermissions = permissions.extra;
  app.missingModules = modules.missing;
  app.extraModules = modules.extra;
  app.sourceChanges = sourceChanges(ours.modules, upstream.modules);
  checked.push({ app, descriptor });
}

writeText(checked.map((item) => item.app));

if (opts.alert) {
  let ok = true;
  for (const { app, descriptor } of checked) {
    const key = `upstream-manifest/${app.id}`;
    const title = `upstream manifest: ${app.id} differs from its Flatpak manifest`;
    if (drifted(app)) ok = runAlert('sync', key, title, alertBody(app, descriptor)) && ok;
    else ok = runAlert('resolve', key, `The Flatpak manifest for ${app.id} matches upstream again.`) && ok;
  }
  process.exit(ok ? 0 : 1);
}

process.exit(checked.some((item) => drifted(item.app)) ? 1 : 0);
