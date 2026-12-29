// In-memory live DOM Keep-Alive cache for FlatPark's heavy listing/hub pages
// (Home `/`, Apps `/apps/`, Collections `/collections/` in any locale).
//
// When leaving a keep-alive page via ClientRouter, its live `<body>` is parked
// inside an offscreen HTMLDocument instead of being discarded. Returning via
// Topbar, a "← ..." back link, or browser Back skips network fetch, SSR/HTML parsing,
// and DOM construction completely, swapping the live DOM back in < 1ms.
import { classifyRoute } from '../lib/skeleton-markup.mjs';

const KEEP_ALIVE_KINDS = new Set(['home', 'apps', 'collections']);
const MAX_KEPT = 4;
const kept = new Map();

function normalizePath(pathname) {
  const raw = pathname || '/';
  return raw.endsWith('/') ? raw : `${raw}/`;
}

function keepAliveKey(pathname) {
  const kind = classifyRoute(pathname);
  return KEEP_ALIVE_KINDS.has(kind) ? normalizePath(pathname) : null;
}

function captureMeta() {
  return {
    title: document.title,
    lang: document.documentElement.lang || '',
    description: document.querySelector('meta[name="description"]')?.getAttribute('content') ?? null,
    canonical: document.querySelector('link[rel="canonical"]')?.getAttribute('href') ?? null,
  };
}

function syncMeta(meta) {
  if (!meta) return;
  if (meta.title) document.title = meta.title;
  if (meta.description !== null) {
    const el = document.querySelector('meta[name="description"]');
    if (el) el.setAttribute('content', meta.description);
  }
  if (meta.canonical !== null) {
    const el = document.querySelector('link[rel="canonical"]');
    if (el) el.setAttribute('href', meta.canonical);
  }
}

function scrubTransientUI(body) {
  // Remove transient overlays/announcers so they never reappear on restore.
  body.querySelectorAll('[data-nav-skeleton], [data-nav-skeleton-boot], .astro-route-announcer').forEach((el) => {
    el.remove();
  });

  // Close open dropdowns, mobile sheets, and search panels cleanly.
  const header = body.querySelector('[data-site-header]');
  if (header instanceof HTMLElement) {
    delete header.dataset.mobileMenuOpen;
    delete header.dataset.mobileSearchOpen;
    header.querySelector('[data-mobile-menu-toggle]')?.setAttribute('aria-expanded', 'false');
  }
  for (const d of body.querySelectorAll('details[data-lang-menu]')) {
    d.open = false;
  }
  for (const panel of body.querySelectorAll('[data-search-results]')) {
    panel.hidden = true;
    panel.innerHTML = '';
  }
  for (const input of body.querySelectorAll('[data-search]')) {
    if (input instanceof HTMLInputElement) {
      input.value = '';
      input.setAttribute('aria-expanded', 'false');
    }
  }
}

function parkBody(key, body, meta) {
  const holder = document.implementation.createHTMLDocument(meta?.title || '');
  if (meta?.lang) holder.documentElement.lang = meta.lang;
  holder.body.replaceWith(holder.adoptNode(body));
  holder.__fpKeepAlive = true;
  holder.__fpMeta = meta;

  kept.delete(key);
  kept.set(key, { doc: holder, meta });
  while (kept.size > MAX_KEPT) {
    kept.delete(kept.keys().next().value);
  }
}

export function initKeepAlive() {
  // Registered after initNavCache() and before initNavSkeleton():
  // on a keep-alive hit, resolves immediately with the parked live Document
  // (zero fetch, zero DOMParser, zero skeleton flash).
  document.addEventListener('astro:before-preparation', (ev) => {
    if (ev.formData) return;
    // The catalog already has the data to render query changes on this page.
    // Let ClientRouter own the history entry while keeping the live DOM.
    if (ev.from.pathname === ev.to.pathname && classifyRoute(ev.to.pathname) === 'apps') {
      ev.loader = async () => { ev.newDocument = document; };
      return;
    }
    const toKey = keepAliveKey(ev.to.pathname);
    if (!toKey) return;
    const entry = kept.get(toKey);
    if (!entry) return;

    // Touch LRU order.
    kept.delete(toKey);
    kept.set(toKey, entry);

    ev.loader = async () => {
      if (ev.signal.aborted) return;
      ev.newDocument = entry.doc;
    };
  });

  // Runs after PageTransition & TopbarNavIndicator's astro:before-swap
  // listeners (inline in <head>), so dark mode, vtDir, and the live green
  // indicator position are already stamped onto ev.newDocument.
  document.addEventListener('astro:before-swap', (ev) => {
    if (ev.newDocument === document) {
      ev.swap = () => {};
      return;
    }
    const rawFromKey = keepAliveKey(ev.from.pathname);
    const rawToKey = keepAliveKey(ev.to.pathname);
    const fromKey = rawFromKey && rawFromKey !== rawToKey ? rawFromKey : null;
    const isRestoring = Boolean(ev.newDocument?.__fpKeepAlive);
    const toKey = isRestoring ? rawToKey : null;

    if (!fromKey && !isRestoring) return;

    const defaultSwap = ev.swap;
    ev.swap = () => {
      const outgoingBody = fromKey ? document.body : null;
      const outgoingMeta = fromKey ? captureMeta() : null;
      if (outgoingBody) scrubTransientUI(outgoingBody);

      if (isRestoring) {
        const newDoc = ev.newDocument;
        const restoredBody = newDoc.body;
        if (toKey) kept.delete(toKey);

        if (newDoc.documentElement.lang) {
          document.documentElement.lang = newDoc.documentElement.lang;
        }
        document.documentElement.classList.toggle(
          'dark',
          newDoc.documentElement.classList.contains('dark'),
        );
        if (newDoc.documentElement.dataset.vtDir) {
          document.documentElement.dataset.vtDir = newDoc.documentElement.dataset.vtDir;
        }
        syncMeta(newDoc.__fpMeta);
        document.body.replaceWith(restoredBody);
      } else {
        defaultSwap();
      }

      if (outgoingBody && outgoingBody !== document.body && fromKey) {
        window.__fpRestoreNavTab?.(outgoingBody, fromKey);
        parkBody(fromKey, outgoingBody, outgoingMeta);
      }
    };
  });
}
