// Build-time data access. The data dir holds catalog.json (light, for the
// index + search) and apps/<id>.json (rich, for detail pages). It is
// env-overridable so the publish pipeline and tests can target any location.
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

export const dataDir = process.env.FLATPARK_DATA_DIR || 'public';

export function loadCatalog() {
  return JSON.parse(readFileSync(join(dataDir, 'catalog.json'), 'utf8'));
}

/**
 * Every app, sorted by name. With `lang`, each app (and every app it names:
 * parent, shared extensions, users, requirements) carries the name upstream
 * ships for that locale in `name`, falling back to the untagged one; the
 * untagged name stays in `defaultName` for what must not change with the
 * reader's language (titles built by app-name.mjs, structured data). Without
 * `lang`, names are left as they are — feeds, llms.txt and OG images are
 * single-language outputs.
 */
export function loadApps(lang) {
  const dir = join(dataDir, 'apps');
  const apps = readdirSync(dir)
    .filter((f) => f.endsWith('.json'))
    .map((f) => JSON.parse(readFileSync(join(dir, f), 'utf8')));
  const out = lang ? localizeApps(apps, lang) : apps;
  return out.sort((a, b) => a.name.localeCompare(b.name, lang));
}

/** The name `app` shows under `lang`: upstream's translation, or its own name. */
export const appName = (app, lang) => (lang && app.names?.[lang]) || app.name;

function localizeApps(apps, lang) {
  const byId = new Map(apps.map((a) => [a.id, a]));
  const nameOf = (id, fallback) => {
    const app = byId.get(id);
    return app ? appName(app, lang) : fallback;
  };
  const ref = (r) => (r?.id ? { ...r, name: nameOf(r.id, r.name) } : r);
  return apps.map((a) => ({
    ...a,
    name: appName(a, lang),
    defaultName: a.name,
    ...(a.parent ? { parent: ref(a.parent) } : {}),
    ...(a.uses ? { uses: a.uses.map(ref) } : {}),
    ...(a.consumers ? { consumers: a.consumers.map(ref) } : {}),
    ...(a.requires ? { requires: a.requires.map((r) => ({ ...r, name: nameOf(r.ref, r.name) })) } : {}),
  }));
}

// An extension (build.extends) is not an app of its own: enrich.mjs files it
// under this section, its parent's page lists it, collections show it like any
// member, and the app lists and counts leave it out unless asked for it. A
// shared extension (build.shared) has no parent: it files here too, and its
// page lists the apps that use it.
export const EXTENSIONS_SECTION = 'extensions';
export const isExtension = (app) => !!app.parent || !!app.shared;

