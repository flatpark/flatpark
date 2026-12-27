// How an app is named where search engines read it: the page <title>, the meta
// description. A Chinese app is searched for by its Chinese name (企业微信, not
// WeCom), so a translated name upstream's metainfo ships (`names`, from
// enrich.mjs) goes next to the untagged one: first on pages in that locale,
// second elsewhere. `defaultName` is the untagged name once loadApps(lang) has
// put the translation in `name`.
export function titleName(app, lang) {
  const own = app.defaultName ?? app.name;
  const names = app.names ?? {};
  const local = names[lang];
  if (local) return local.includes(own) ? local : `${local} (${own})`;
  // A page in a locale the app has no name for: the first translation still
  // helps the people who search for it under that name.
  const alt = Object.values(names)[0];
  if (!alt) return own;
  // "码小妹 · EBCrypto" already says both.
  return alt.includes(own) ? alt : `${own} (${alt})`;
}

// A Windows program run with Wine: "wine" is half of what people search for.
export const runsWithWine = (app) =>
  (app.requires ?? []).some((r) => r.ref?.startsWith('org.winehq.Wine')) ||
  (app.tags ?? []).some((tag) => tag.toLowerCase() === 'wine');
