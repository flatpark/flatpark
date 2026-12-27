// Client half of components/LangSuggest.astro: offer the reader's own language
// on a page that is in another one.
//
// Stays quiet when
// - the reader has already picked a language with the switcher (the `lang`
//   cookie, the same signal the edge redirect on `/` defers to),
// - the browser asks for nothing we ship (no match is not "suggest English"),
// - the page already is that language, or
// - the reader dismissed this very offer before (remembered per language, so a
//   dismissed German hint does not also silence a later Polish one).
//
// The switch link carries `data-lang-pick`, so the layout's switcher handler
// writes the cookie on click exactly as a pick from the menu would.
import { defaultLang, locales } from '../i18n/config.mjs';
import { cookieLocale, matchLocale } from '../i18n/negotiate.mjs';

const DISMISSED_KEY = 'fp-lang-suggest-dismissed';

const pageLang = (pathname) => {
  const first = pathname.split('/')[1] ?? '';
  return first !== defaultLang && locales.includes(first) ? first : defaultLang;
};

/** This page's path under `lang`, mirroring `stripLang` + `localizePath`. */
const pathIn = (pathname, lang) => {
  const current = pageLang(pathname);
  const bare = current === defaultLang ? pathname : pathname.slice(current.length + 1) || '/';
  return lang === defaultLang ? bare : `/${lang}${bare}`;
};

const readDismissed = () => {
  try {
    const list = JSON.parse(localStorage.getItem(DISMISSED_KEY) || '[]');
    return Array.isArray(list) ? list : [];
  } catch {
    return [];
  }
};

const browserLanguages = () =>
  (navigator.languages?.length ? navigator.languages : [navigator.language]).filter(Boolean).join(',');

export function initLangSuggest({ signal } = {}) {
  const box = document.querySelector('[data-lang-suggest]');
  if (!box) return;
  // The flag survives ClientRouter swaps (the box does not), so a hint that was
  // already up reappears in place on the next page instead of sliding in again.
  const w = window;
  const hide = () => {
    box.hidden = true;
    w.__fpLangSuggestShown = false;
  };

  let offers = {};
  try {
    offers = JSON.parse(document.querySelector('[data-lang-suggest-offers]')?.textContent || '{}');
  } catch {}

  const current = pageLang(location.pathname);
  const target = matchLocale(browserLanguages());
  if (
    cookieLocale(document.cookie) ||
    !target ||
    target === current ||
    !offers[target] ||
    readDismissed().includes(target)
  ) {
    hide();
    return;
  }

  const offer = offers[target];
  box.setAttribute('lang', offer.htmlLang);
  box.setAttribute('aria-label', `${offer.text} ${offer.action}`);
  box.querySelector('[data-lang-suggest-text]').textContent = offer.text;
  const go = box.querySelector('[data-lang-suggest-go]');
  go.textContent = offer.action;
  go.href = `${pathIn(location.pathname, target)}${location.search}${location.hash}`;
  go.hreflang = offer.htmlLang;
  go.dataset.langPick = target;
  const dismiss = box.querySelector('[data-lang-suggest-dismiss]');
  dismiss.setAttribute('aria-label', offer.dismiss);
  dismiss.title = offer.dismiss;

  go.addEventListener('click', () => { w.__fpLangSuggestShown = false; }, { signal });
  dismiss.addEventListener('click', () => {
    try {
      localStorage.setItem(DISMISSED_KEY, JSON.stringify([...new Set([...readDismissed(), target])]));
    } catch {}
    w.__fpLangSuggestShown = false;
    box.dataset.entering = '';
    const done = () => { box.hidden = true; };
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) done();
    else box.addEventListener('transitionend', done, { once: true, signal });
  }, { signal });

  box.hidden = false;
  if (w.__fpLangSuggestShown) return;
  w.__fpLangSuggestShown = true;
  // Let the reader see the page first; the hint is secondary to what they came for.
  box.dataset.entering = '';
  const timer = setTimeout(() => {
    requestAnimationFrame(() => { delete box.dataset.entering; });
  }, 600);
  signal?.addEventListener('abort', () => clearTimeout(timer), { once: true });
}
