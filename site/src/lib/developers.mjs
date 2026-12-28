import { isExtension } from './data.mjs';

// Developer identity from flatpark.yml's `developer:` block (enrich.mjs
// writes app.developerInfo). Person and organization apps group by their
// GitHub username, company apps by the host of their official site; every
// developer gets a page at /developers/<slug>/.
export function developerGroups(apps) {
  const groups = new Map();
  for (const app of apps) {
    const info = app?.developerInfo;
    if (!info?.key || !info?.slug) continue;
    let group = groups.get(info.key);
    if (!group) {
      group = {
        key: info.key,
        slug: info.slug,
        type: info.type,
        github: info.github || '',
        url: info.url || '',
        href: info.href || '',
        name: '',
        overrideName: '',
        fallbackName: '',
        apps: [],
      };
      groups.set(info.key, group);
    }
    group.apps.push(app);
    if (!group.overrideName && info.name) group.overrideName = info.name;
    if (!group.fallbackName && app.developer) group.fallbackName = app.developer;
  }
  for (const group of groups.values()) {
    group.name = group.overrideName || group.fallbackName || group.github || group.url || group.slug;
    group.linkKind = group.url ? 'website' : 'github';
    group.avatar =
      group.type === 'company'
        ? ''
        : `https://github.com/${group.github}.png?size=160`;
  }
  return [...groups.values()];
}

/** Every developer with a `developer:` block, for /developers/<slug>/ pages. */
export function loadDevelopers(apps) {
  return developerGroups(apps);
}

/**
 * Avatar fallback: two Latin letters or digits when the name has them, else
 * its first two characters (a name in another script).
 */
export function developerInitials(name) {
  return (
    (name.match(/[A-Za-z0-9]/g) ?? []).slice(0, 2).join('').toUpperCase() ||
    name.slice(0, 2).toUpperCase()
  );
}

// Words that mark a build of an app rather than an app of its own: release
// channels, regional editions, a GUI or Electron flavour of the same tool.
// Hardware flavours (CUDA, Vulkan, CPU) are in parentheses and dropped whole.
const VARIANT_WORDS = new Set([
  'nightly', 'beta', 'preview', 'canary', 'insiders', 'dev', 'edge',
  'cn', 'intl', 'global', 'china', 'gui', 'cli', 'electron', 'lite',
]);
const baseName = (app) => {
  const words = (app.defaultName ?? app.name)
    .toLowerCase()
    .replace(/\([^)]*\)/g, ' ')
    .split(/\s+/)
    .filter(Boolean);
  while (words.length > 1 && VARIANT_WORDS.has(words.at(-1))) words.pop();
  return words.join(' ');
};
const sourceKey = (app) =>
  String(app.sourceUrl || '').toLowerCase().replace(/\.git$/, '').replace(/\/+$/, '');

/**
 * Two apps are builds of one product when their names match once the
 * variant words are gone, or when they come from the same upstream source and
 * one name extends the other (Ardia / Ardia Nightly, 7-Zip / 7-Zip GUI). A
 * shared source alone is not enough: a monorepo ships several distinct apps.
 */
const sameProduct = (a, b) => {
  const na = baseName(a);
  const nb = baseName(b);
  if (na === nb) return true;
  const src = sourceKey(a);
  if (!src || src !== sourceKey(b)) return false;
  return na.startsWith(nb + ' ') || nb.startsWith(na + ' ');
};

/**
 * Groups `apps` (most installed first) into products: each entry is the most
 * installed build, the first in its group.
 */
function distinctProducts(apps) {
  const groups = [];
  for (const app of apps) {
    const group = groups.find((g) => g.some((member) => sameProduct(member, app)));
    if (group) group.push(app);
    else groups.push([app]);
  }
  return groups.map((g) => g[0]);
}

/**
 * The /developers/ index: developers with at least `min` distinct apps, each
 * carrying `listed` (one app per product, most installed first), `count` and
 * `installs`, the sum of the 30-day installs of all their apps, every build
 * included (0 without stats). Extensions do not count, and neither do builds
 * of one app (GPU flavours, a nightly channel): a developer whose apps are all
 * one product already shows on that app's page.
 */
export function indexedDevelopers(apps, min = 2) {
  const installs = (a) => (typeof a.stats?.installs30 === 'number' ? a.stats.installs30 : 0);
  return developerGroups(apps)
    .map((d) => {
      const all = d.apps
        .filter((a) => !isExtension(a))
        .sort((a, b) => installs(b) - installs(a) || a.name.localeCompare(b.name));
      const listed = distinctProducts(all);
      return { ...d, listed, count: listed.length, installs: all.reduce((s, a) => s + installs(a), 0) };
    })
    .filter((d) => d.count >= min);
}
