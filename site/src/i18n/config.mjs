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
    // CJK runs words together, so a heading split into lead + accent spans
    // takes no space between them.
    wordSpace: false,
  },
  de: { label: 'Deutsch', htmlLang: 'de', ogLocale: 'de_DE', appstream: ['de', 'de-de', 'de-at', 'de-ch'] },
  'pt-BR': {
    label: 'Português (Brasil)',
    htmlLang: 'pt-BR',
    ogLocale: 'pt_BR',
    appstream: ['pt-br', 'pt'],
  },
  es: {
    label: 'Español',
    htmlLang: 'es',
    ogLocale: 'es_ES',
    appstream: ['es', 'es-es', 'es-419', 'es-mx', 'es-ar'],
  },
  fr: { label: 'Français', htmlLang: 'fr', ogLocale: 'fr_FR', appstream: ['fr', 'fr-fr', 'fr-ca', 'fr-be'] },
  id: { label: 'Bahasa Indonesia', htmlLang: 'id', ogLocale: 'id_ID', appstream: ['id', 'id-id'] },
  nl: { label: 'Nederlands', htmlLang: 'nl', ogLocale: 'nl_NL', appstream: ['nl', 'nl-nl', 'nl-be'] },
  it: { label: 'Italiano', htmlLang: 'it', ogLocale: 'it_IT', appstream: ['it', 'it-it'] },
  pl: { label: 'Polski', htmlLang: 'pl', ogLocale: 'pl_PL', appstream: ['pl', 'pl-pl'] },
};

/** An AppStream `xml:lang` value in the form `appstream` lists compare against. */
export const normalizeAppstreamLang = (tag) =>
  String(tag ?? '').trim().replace(/@.*$/, '').replace(/_/g, '-').toLowerCase();

export const locales = Object.keys(languages);

/** Locales that carry a URL prefix, i.e. everything but the default. */
export const prefixedLocales = locales.filter((l) => l !== defaultLang);
