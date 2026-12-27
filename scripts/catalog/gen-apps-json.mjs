#!/usr/bin/env node
// Registry -> site/public/catalog.json + a base apps/<id>.json per app (+ icons).
// Run through gen-apps-json.sh, which loads config/flatpark.conf, resolves the
// app ids (scan-registry.sh) and passes both in: the config through the
// environment, the ids as arguments. One process for the whole catalog: the
// bash version this replaces forked a subshell per JSON field and node per app.
//
// Defaults and env overrides follow load_app (scripts/lib/common.sh): a
// non-empty APP_SRC, MANIFEST, UPDATE_MODE, APP_REF_URL, APP_ICON,
// APP_CATEGORY, APP_TAGS, APP_SOURCE_URL or APP_WEBSITE wins over the
// descriptor.
import { copyFileSync, existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, extname, join } from 'node:path';
import { parse } from '../read-descriptor.mjs';

const env = process.env;
const need = (k) => {
  if (!env[k]) throw new Error(`gen-apps-json.mjs: ${k} is not set`);
  return env[k];
};
const registryDir = need('REGISTRY_DIR');
const catalogFile = need('CATALOG_FILE');
const appsDataDir = need('APPS_DATA_DIR');
const iconsDir = need('ICONS_DIR');
const repoUrl = env.REPO_URL || '';
const remoteName = env.REMOTE_NAME || '';
const ids = process.argv.slice(2);
if (!ids.length) throw new Error('gen-apps-json.mjs: no app ids');

const assetName = (s) => s.replace(/[^A-Za-z0-9._-]+/g, '-');
const trimSlash = (s) => s.replace(/\/$/, '');

function loadApp(id) {
  const record = join(registryDir, id, 'flatpark.yml');
  const d = parse(record);
  if (d.id !== id) throw new Error(`registry id mismatch: wanted ${id} got ${d.id}`);
  const src = env.APP_SRC || dirname(record);
  return {
    id,
    name: d.name,
    summary: d.summary,
    branch: d.branch || 'stable',
    arches: d.arches,
    extends: d.extends || '',
    shared: d.shared,
    src,
    manifest: env.MANIFEST || `${src}/${d.manifest}`,
    updateMode: env.UPDATE_MODE || d.mode || 'manual',
    category: env.APP_CATEGORY || d.category || 'Apps',
    subcategories: d.subcategories || [],
    tags: (env.APP_TAGS || (d.tags || []).join(', '))
      .split(',')
      .map((t) => t.trim())
      .filter(Boolean),
    website: env.APP_WEBSITE || d.website || '',
    sourceUrl: env.APP_SOURCE_URL || d.source_url || '',
    refUrl: env.APP_REF_URL || `${trimSlash(repoUrl)}/${id}.flatpakref`,
    iconFile: env.APP_ICON || '',
  };
}

// Copy the app's icon into ICONS_DIR and return its site URL, or null.
function iconUrl(app) {
  let icon = app.iconFile;
  for (const ext of ['svg', 'png']) {
    if (!icon && existsSync(`${app.src}/${app.id}.${ext}`)) icon = `${app.src}/${app.id}.${ext}`;
  }
  if (!icon || !existsSync(icon)) return null;
  const name = `${assetName(app.id)}${extname(icon)}`;
  copyFileSync(icon, join(iconsDir, name));
  return `/icons/${name}`;
}

mkdirSync(dirname(catalogFile), { recursive: true });
mkdirSync(appsDataDir, { recursive: true });
mkdirSync(iconsDir, { recursive: true });
// A fresh per-app set each run so removed apps do not linger.
for (const f of readdirSync(appsDataDir)) if (f.endsWith('.json')) rmSync(join(appsDataDir, f));

const remoteCmd = `flatpak --user remote-add --if-not-exists ${remoteName} ${env.REPO_FILE_URL || ''}`;
const apps = ids.map(loadApp);
for (const app of apps) app.icon = iconUrl(app);

// --- light catalog.json (drives the index grid + client-side search) ---
const catalog = {
  repo: {
    title: env.REPO_TITLE || '',
    comment: env.REPO_COMMENT || '',
    homepage: env.REPO_HOMEPAGE || '',
    remoteName,
    remoteUrl: repoUrl,
    repoFileUrl: env.REPO_FILE_URL || '',
    runtimeRemoteName: env.RUNTIME_REMOTE_NAME || '',
    runtimeRepoUrl: env.RUNTIME_REPO_URL || '',
    remoteCmd,
  },
  apps: apps.map((a) => ({
    id: a.id,
    name: a.name,
    summary: a.summary,
    category: a.category,
    subcategories: a.subcategories,
    tags: a.tags,
    updateMode: a.updateMode,
    // Public upstream link; the release-hook Worker uses it to verify that
    // an "app X released tag Y" ping names the repo we actually track.
    sourceUrl: a.sourceUrl,
    icon: a.icon,
  })),
};
writeFileSync(catalogFile, JSON.stringify(catalog, null, 2) + '\n');

// --- base per-app apps/<id>.json (enrichment fills the rest) ---
const packagingBase = `${trimSlash(env.PACKAGING_REPO_URL || '')}/tree/${env.PACKAGING_BRANCH || ''}/registry`;
for (const a of apps) {
  // No --user: flatpak routes to whichever single remote the user configured
  // (system or user). Forcing --user would break a system-only setup. The
  // /setup page still teaches the explicit per-user vs system commands.
  // An extension installs with its parent, in the same command. A shared
  // extension (build.shared) has none: it comes with each app that declares
  // it, and the command installs it on its own: --no-auto-pin, or Flatpak
  // pins it and `flatpak uninstall --unused` keeps it after the last app
  // using it is gone (docs/packagers/extensions.md#optional-shared-extensions).
  const installCmd = [
    'flatpak install',
    a.shared ? ' --no-auto-pin' : '',
    ` ${remoteName}`,
    a.extends ? ` ${a.extends}` : '',
    ` ${a.id}`,
  ].join('');
  const out = {
    id: a.id,
    name: a.name,
    summary: a.summary,
    branch: a.branch,
    arches: a.arches,
    category: a.category,
    subcategories: a.subcategories,
    tags: a.tags,
    updateMode: a.updateMode,
    icon: a.icon,
    refUrl: a.refUrl,
    installCmd,
    remoteCmd,
    website: a.website,
    sourceUrl: a.sourceUrl,
    packagingUrl: `${packagingBase}/${a.id}`,
    _srcDir: a.src,
    _manifest: a.manifest,
  };
  writeFileSync(join(appsDataDir, `${a.id}.json`), JSON.stringify(out, null, 2) + '\n');
}

console.error(`[flatpark] wrote ${catalogFile} + ${apps.length} app file(s) -> ${appsDataDir}`);
