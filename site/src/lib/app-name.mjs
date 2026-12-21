// How an app is named where search engines read it: the page <title>, the meta
// description. A Chinese app is searched for by its Chinese name (企业微信, not
// WeCom), so a name upstream's metainfo ships in Simplified Chinese (nameZh,
// from enrich.mjs) goes next to the English one, first on the Chinese pages.
export function titleName(app, lang) {
  const zh = app.nameZh;
  if (!zh) return app.name;
  // "码小妹 · EBCrypto" already says both.
  if (zh.includes(app.name)) return zh;
  return lang.startsWith('zh') ? `${zh} (${app.name})` : `${app.name} (${zh})`;
}

// A Windows program run with Wine: "wine" is half of what people search for.
export const runsWithWine = (app) =>
  (app.requires ?? []).some((r) => r.ref?.startsWith('org.winehq.Wine')) ||
  (app.tags ?? []).some((tag) => tag.toLowerCase() === 'wine');
