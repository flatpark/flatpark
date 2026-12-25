// The locale table, in plain JS so `astro.config.mjs` can import it too — the
// Astro i18n routing config and the runtime translation layer must never drift
// apart, so both read this one file.
//
// `htmlLang` feeds <html lang> and hreflang; `ogLocale` feeds og:locale, which
// wants the underscored POSIX-ish form rather than the BCP-47 tag.
//
// `appstream` lists the metainfo `xml:lang` tags whose translated <name> an app
// shows under this locale, best first. Tags are compared lowercased with `_`
// read as `-` (zh_CN == zh-cn), so list each once in that form. The default
// locale has none: it shows the untagged name. Adding a locale here is all it
// takes for apps whose metainfo carries a name in it to show that name.
export const defaultLang = 'en';

export const languages = {
  en: { label: 'English', htmlLang: 'en', ogLocale: 'en_US' },
  'zh-Hans': {
    label: '简体中文',
    htmlLang: 'zh-Hans',
    ogLocale: 'zh_CN',
    appstream: ['zh-hans', 'zh-hans-cn', 'zh-cn', 'zh-sg', 'zh'],
  },
};

/** An AppStream `xml:lang` value in the form `appstream` lists compare against. */
export const normalizeAppstreamLang = (tag) =>
  String(tag ?? '').trim().replace(/@.*$/, '').replace(/_/g, '-').toLowerCase();

export const locales = Object.keys(languages);

/** Locales that carry a URL prefix, i.e. everything but the default. */
export const prefixedLocales = locales.filter((l) => l !== defaultLang);
