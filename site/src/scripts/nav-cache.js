const TTL_MS = 60_000;
const MAX_ENTRIES = 10;
const HOVER_DELAY_MS = 80;
const cache = new Map();
let parsedEntry = null;

const keyOf = (href) => {
  const url = new URL(href, location.href);
  url.hash = '';
  return url.href;
};

const fresh = (entry) => !!entry && Date.now() - entry.at < TTL_MS;

function linkOf(target) {
  const a = target instanceof Element ? target.closest('a[href]') : null;
  if (!(a instanceof HTMLAnchorElement)) return null;
  if (a.target && a.target !== '_self') return null;
  if (a.hasAttribute('download') || a.hasAttribute('data-astro-reload') || a.dataset.astroPrefetch === 'false') return null;
  const url = new URL(a.href, location.href);
  if (url.origin !== location.origin) return null;
  if (url.pathname === location.pathname && url.search === location.search) return null;
  return a;
}

function warm(href) {
  if (navigator.connection?.saveData) return;
  const key = keyOf(href);
  if (fresh(cache.get(key))) return;
  const html = fetch(key, { credentials: 'same-origin' })
    .then((res) => {
      const type = (res.headers.get('content-type') || '').split(';', 1)[0].trim();
      return res.ok && !res.redirected && type === 'text/html' ? res.text() : null;
    })
    .catch(() => null);
  const entry = { at: Date.now(), html, doc: null };
  cache.delete(key);
  cache.set(key, entry);
  while (cache.size > MAX_ENTRIES) cache.delete(cache.keys().next().value);
  html.then((text) => {
    if (text === null) return;
    const parse = () => {
      if (cache.get(key) !== entry) return;
      if (parsedEntry && parsedEntry !== entry) parsedEntry.doc = null;
      entry.doc = parseDoc(text);
      parsedEntry = entry;
    };
    if ('requestIdleCallback' in window) requestIdleCallback(parse, { timeout: 1000 });
    else setTimeout(parse, 0);
  });
}

function parseDoc(html) {
  const doc = new DOMParser().parseFromString(html, 'text/html');
  doc.querySelectorAll('noscript').forEach((el) => el.remove());
  return doc;
}

function preloadStyles(doc) {
  const pending = [];
  for (const el of doc.querySelectorAll('head link[rel=stylesheet]')) {
    const href = el.getAttribute('href');
    if (!href || document.querySelector(`link[rel=stylesheet][href="${href}"]`)) continue;
    const link = document.createElement('link');
    link.rel = 'preload';
    link.as = 'style';
    link.href = href;
    pending.push(new Promise((resolve) => {
      link.addEventListener('load', resolve);
      link.addEventListener('error', resolve);
      document.head.append(link);
    }));
  }
  return Promise.all(pending);
}

export function initNavCache() {
  let timer = 0;
  let hovered = null;
  const cancel = () => {
    clearTimeout(timer);
    hovered = null;
  };

  document.addEventListener('pointerover', (e) => {
    if (e.pointerType === 'touch') return;
    const a = linkOf(e.target);
    if (!a || a === hovered) return;
    cancel();
    hovered = a;
    timer = setTimeout(() => warm(a.href), HOVER_DELAY_MS);
  }, { passive: true });
  document.addEventListener('pointerout', (e) => {
    if (hovered && !(e.relatedTarget instanceof Node && hovered.contains(e.relatedTarget))) cancel();
  }, { passive: true });
  document.addEventListener('pointerdown', (e) => {
    const a = linkOf(e.target);
    if (a) warm(a.href);
  }, { passive: true });
  document.addEventListener('focusin', (e) => {
    const a = linkOf(e.target);
    if (a) warm(a.href);
  });

  document.addEventListener('astro:before-preparation', (ev) => {
    const key = keyOf(ev.to.href);
    const entry = cache.get(key);
    cache.delete(key);
    if (ev.formData || !fresh(entry)) return;
    const fallback = ev.loader;
    ev.loader = async () => {
      const html = await entry.html;
      if (ev.signal.aborted) return;
      if (html === null) return fallback();
      const doc = entry.doc ?? parseDoc(html);
      entry.doc = null;
      if (parsedEntry === entry) parsedEntry = null;
      if (!doc.querySelector('[name="astro-view-transitions-enabled"]')) {
        ev.preventDefault();
        return;
      }
      ev.newDocument = doc;
      await preloadStyles(doc);
    };
  });
}
