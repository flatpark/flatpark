// Context-aware back link for detail pages (App detail & Collection detail).
// Records the actual in-site origin page on ClientRouter `push` navigations
// (keyed by Astro's `history.state.index`, persisted in sessionStorage across
// reloads) so clicking "← ..." returns to whichever page the user came from
// (Home, Apps, a filtered category, a Collection, or another App) with
// scroll position restored via `history.back()`, while gracefully falling back
// to the SSR href on direct/external visits.

const STORAGE_KEY = 'fp:back-origins';
const MAX_ENTRIES = 40;

let pendingOrigin = null;
let initialized = false;

function readStore() {
  try {
    const raw = sessionStorage.getItem(STORAGE_KEY);
    const parsed = raw ? JSON.parse(raw) : {};
    return parsed && typeof parsed === 'object' ? parsed : {};
  } catch {
    return {};
  }
}

function writeStore(store) {
  try {
    const keys = Object.keys(store);
    if (keys.length > MAX_ENTRIES) {
      for (const k of keys.slice(0, keys.length - MAX_ENTRIES)) delete store[k];
    }
    sessionStorage.setItem(STORAGE_KEY, JSON.stringify(store));
  } catch {}
}

function currentPageLabel() {
  // On /apps/?section=<slug>, use the active category label when filtered.
  const activeFilter = document.querySelector('.seg-side.is-active[data-section-filter]');
  if (activeFilter && activeFilter.dataset.sectionFilter) {
    const label = activeFilter.querySelector('span')?.textContent?.trim();
    if (label) return label;
  }
  const h1 = document.querySelector('main h1')?.textContent?.trim();
  if (h1) return h1;
  return document.title.split('—')[0].trim();
}

export function initBackTracker() {
  if (initialized) return;
  initialized = true;

  document.addEventListener('astro:before-preparation', (ev) => {
    if (ev.navigationType !== 'push') {
      pendingOrigin = null;
      return;
    }
    const fromHref = ev.from.pathname + ev.from.search;
    const toHref = ev.to.pathname + ev.to.search;
    if (fromHref === toHref) {
      pendingOrigin = null;
      return;
    }
    pendingOrigin = {
      href: fromHref,
      label: currentPageLabel(),
      lang: document.documentElement.lang || '',
      canHistoryBack: true,
    };
  });
}

export function bindBackLinks({ signal } = {}) {
  const idx = history.state?.index ?? 0;
  const currentHref = location.pathname + location.search;
  const currentLang = document.documentElement.lang || '';
  const store = readStore();

  if (pendingOrigin && pendingOrigin.href !== currentHref) {
    store[String(idx)] = pendingOrigin;
    writeStore(store);
  }
  pendingOrigin = null;

  const links = document.querySelectorAll('a[data-back-link]');
  if (!links.length) return;

  let origin = store[String(idx)];

  // Drop stale/cross-locale or self-referential entries.
  if (
    !origin ||
    origin.href === currentHref ||
    (origin.lang && currentLang && origin.lang !== currentLang)
  ) {
    origin = null;
  }

  // Fallback for non-SPA in-site navigation (e.g. full-page load from the home page).
  if (!origin && document.referrer) {
    try {
      const ref = new URL(document.referrer);
      const refHref = ref.pathname + ref.search;
      if (ref.origin === location.origin && refHref !== currentHref) {
        origin = { href: refHref, label: '', lang: currentLang, canHistoryBack: history.length > 1 };
      }
    } catch {}
  }

  if (!origin) return;

  for (const link of links) {
    link.setAttribute('href', origin.href);
    if (origin.label) {
      const labelEl = link.querySelector('[data-back-label]');
      if (labelEl) {
        labelEl.textContent = origin.label;
      } else {
        link.textContent = origin.label;
      }
    }
    if (origin.canHistoryBack) {
      link.addEventListener(
        'click',
        (e) => {
          if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) {
            return;
          }
          if (history.length > 1) {
            e.preventDefault();
            history.back();
          }
        },
        { signal },
      );
    }
  }
}
