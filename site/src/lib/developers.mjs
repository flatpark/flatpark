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
