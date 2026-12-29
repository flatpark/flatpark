// Global readiness-gated skeleton overlay for FlatPark.
// - On initial cold load / hard refresh: Base.astro renders the exact route
//   skeleton as the VERY FIRST child of <body> and enables `html.fp-boot`
//   synchronously in <head>, so the skeleton paints on frame 1 before <main>
//   parses or streams images. This module promotes critical first-screen images
//   to eager, waits until both initPage() (first astro:page-load) AND those
//   critical images finish decoding (with a safety cap), then fades out the
//   boot skeleton cleanly into the ready page.
// - During ClientRouter navigation: wraps `ev.loader` after `initNavCache()`,
//   waits for BOTH the target HTML AND its critical first-screen images to
//   load & decode (with a safety cap), and shows a matching page skeleton
//   whenever waiting exceeds NAV_DELAY_MS. Warm/cached routes resolve before
//   NAV_DELAY_MS and never flash a skeleton.
import { buildSkeletonMarkup, classifyRoute, escapeHtml } from '../lib/skeleton-markup.mjs';

const NAV_DELAY_MS = 100;
const ASSET_TIMEOUT_MS = 3500;
// Track image URLs already loaded & decoded in this session so returning to
// visited pages (especially the home page's 27 first-screen icons) skips redundant
// Image allocations and parallel decode() bursts before the View Transition.
const decodedUrls = new Set();

function getLoadingLabel() {
  try {
    const raw = document.querySelector('[data-i18n]')?.textContent;
    if (raw) {
      const parsed = JSON.parse(raw);
      if (typeof parsed.loading === 'string' && parsed.loading) return parsed.loading;
    }
  } catch {}
  return 'Loading…';
}

function collectUniqueImages(nodeLists, limit, { sameOriginOnly = false } = {}) {
  const out = [];
  const seen = new Set();
  for (const list of nodeLists) {
    for (const el of list) {
      if (out.length >= limit) return out;
      if (el.closest('[hidden]')) continue;
      const rawSrc = el.getAttribute('src');
      if (!rawSrc || rawSrc.startsWith('data:')) continue;
      let parsed;
      try {
        parsed = new URL(rawSrc, location.href);
      } catch {
        continue;
      }
      if (sameOriginOnly && parsed.origin !== location.origin) continue;
      const resolved = parsed.href;
      if (seen.has(resolved)) continue;
      seen.add(resolved);
      out.push({ el, url: resolved });
    }
  }
  return out;
}

function collectCriticalImages(doc, kind, search) {
  if (kind === 'home') {
    // Only visible above-the-fold images: active Featured slide (skip hidden
    // slides), right-hand Bento mosaic & spotlight tiles, and dual leaderboards.
    const activeSlide =
      doc.querySelectorAll('[data-fcarousel] [data-fslide]:not(.invisible) img');
    const heroFallback = activeSlide.length
      ? activeSlide
      : doc.querySelectorAll('[data-fcarousel] [data-fslide]:first-of-type img');
    const bentoRight = doc.querySelectorAll('main > section:nth-of-type(2) .lg\\:col-span-5 img');
    const boards = doc.querySelectorAll('main > section:nth-of-type(3) img');
    return collectUniqueImages([heroFallback, bentoRight, boards], 30);
  }

  if (kind === 'apps') {
    const section = new URLSearchParams(search || '').get('section') || '';
    const selector = section
      ? `[data-app-card][data-section="${CSS.escape(section)}"] img`
      : '[data-app-card]:not([data-section="extensions"]) img';
    return collectUniqueImages([doc.querySelectorAll(selector)], 12);
  }

  if (kind === 'collections') {
    // Prioritize local same-origin icons on the lead collection cards and hero
    // marquee; never stall the skeleton waiting on third-party GitHub avatars
    // or hotlinked external screenshots.
    const cards = doc.querySelectorAll('main > section:nth-of-type(2) img');
    const hero = doc.querySelectorAll('main > section:nth-of-type(1) img');
    return collectUniqueImages([cards, hero], 24, { sameOriginOnly: true });
  }

  if (kind === 'app-detail') {
    // Gate on the local app icon + at most the first visible screenshot (skip
    // hidden carousel slides).
    const icon = doc.querySelectorAll('main > section:first-of-type img');
    const firstShot = doc.querySelectorAll('[data-slide]:first-of-type img');
    return collectUniqueImages([icon, firstShot], 2);
  }

  if (kind === 'collection-detail') {
    return collectUniqueImages([doc.querySelectorAll('main img')], 12);
  }

  if (kind === 'docs') {
    return collectUniqueImages([doc.querySelectorAll('main img')], 4);
  }

  return collectUniqueImages([doc.querySelectorAll('main img')], 6);
}

function preloadImageUrl(url) {
  if (decodedUrls.has(url)) return Promise.resolve();
  return new Promise((resolve) => {
    const img = new Image();
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      resolve();
    };
    const decodeAndFinish = () => {
      if (settled) return;
      if (img.naturalWidth > 0 && typeof img.decode === 'function') {
        img.decode().then(
          () => {
            decodedUrls.add(url);
            finish();
          },
          finish,
        );
      } else {
        if (img.naturalWidth > 0) decodedUrls.add(url);
        finish();
      }
    };
    img.onload = decodeAndFinish;
    img.onerror = finish;
    img.src = url;
    if (img.complete) decodeAndFinish();
  });
}

function waitForExistingImage(img, url) {
  return new Promise((resolve) => {
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      resolve();
    };
    const decodeAndFinish = () => {
      if (settled) return;
      if (img.naturalWidth > 0 && typeof img.decode === 'function') {
        img.decode().then(
          () => {
            if (url) decodedUrls.add(url);
            finish();
          },
          finish,
        );
      } else {
        if (img.naturalWidth > 0 && url) decodedUrls.add(url);
        finish();
      }
    };
    if (img.complete) {
      decodeAndFinish();
      return;
    }
    img.addEventListener('load', decodeAndFinish, { once: true });
    img.addEventListener('error', finish, { once: true });
  });
}

function raceWithCap(promises, { signal, timeoutMs = ASSET_TIMEOUT_MS } = {}) {
  if (!promises.length) return Promise.resolve();
  return new Promise((resolve) => {
    let settled = false;
    const done = () => {
      if (settled) return;
      settled = true;
      clearTimeout(cap);
      signal?.removeEventListener('abort', done);
      resolve();
    };
    const cap = setTimeout(done, timeoutMs);
    if (signal) {
      if (signal.aborted) {
        done();
        return;
      }
      signal.addEventListener('abort', done, { once: true });
    }
    Promise.all(promises).then(done, done);
  });
}

function nextFrame() {
  return new Promise((resolve) => requestAnimationFrame(() => resolve()));
}

function waitMs(ms, signal) {
  if (ms <= 0) return Promise.resolve();
  return new Promise((resolve) => {
    let settled = false;
    const done = () => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      signal?.removeEventListener('abort', done);
      resolve();
    };
    const timer = setTimeout(done, ms);
    if (signal) {
      if (signal.aborted) {
        done();
        return;
      }
      signal.addEventListener('abort', done, { once: true });
    }
  });
}

function consumeCardTapWait(toHref) {
  const gate = window.__fpCardTapGate;
  window.__fpCardTapGate = null;
  if (!gate || !toHref || gate.href !== toHref) return 0;
  const remaining = gate.until - performance.now();
  return remaining > 0 ? Math.min(remaining, 160) : 0;
}

export function initNavSkeleton() {
  let navSeq = 0;
  let activeNav = 0;
  let overlay = null;
  let initialAbort = null;

  // Resolves right after initPage() finishes on the initial astro:page-load
  // (Base.astro registers initPage before calling initNavSkeleton).
  let resolveInitialPageReady = null;
  const initialPageReady = new Promise((resolve) => {
    resolveInitialPageReady = resolve;
  });

  const clearBootFallback = () => {
    if (window.__fpBootFallback) {
      clearTimeout(window.__fpBootFallback);
      window.__fpBootFallback = 0;
    }
  };

  const cleanupBootFlag = () => {
    clearBootFallback();
    document.documentElement.classList.remove('fp-boot');
  };

  const hideSkeleton = (fade = false) => {
    const el = overlay;
    if (!el) {
      cleanupBootFlag();
      return;
    }
    overlay = null;
    clearBootFallback();

    const finish = () => {
      el.remove();
      document.documentElement.classList.remove('fp-boot');
    };

    if (!fade || matchMedia('(prefers-reduced-motion: reduce)').matches) {
      finish();
      return;
    }

    el.classList.add('is-leaving');
    let done = false;
    const once = () => {
      if (done) return;
      done = true;
      finish();
    };
    el.addEventListener('transitionend', once, { once: true });
    setTimeout(once, 220);
  };

  const showSkeleton = (to) => {
    const kind = classifyRoute(to?.pathname);
    const label = escapeHtml(getLoadingLabel());
    const content = `<span class="sr-only">${label}</span><div aria-hidden="true">${buildSkeletonMarkup(kind)}</div>`;

    // Once a skeleton is shown, override the directional slide with a pure
    // non-directional crossfade so the ready page reveals cleanly in place.
    document.documentElement.dataset.vtDir = 'skeleton';

    if (overlay && overlay.isConnected) {
      overlay.classList.remove('is-leaving');
      if (overlay.dataset.skeletonKind !== kind) {
        overlay.dataset.skeletonKind = kind;
        overlay.innerHTML = content;
      }
      return;
    }

    const el = document.createElement('div');
    el.className = 'nav-skeleton';
    el.dataset.navSkeleton = '';
    el.dataset.skeletonKind = kind;
    el.setAttribute('role', 'status');
    el.setAttribute('aria-busy', 'true');
    el.setAttribute('aria-live', 'polite');
    el.innerHTML = content;
    document.body.append(el);
    overlay = el;
  };

  // Initial cold load / hard refresh: adopt the SSR-first boot skeleton that is
  // already painted on frame 1, hold it until initPage() + critical first-screen
  // images + fonts are ready (capped at ASSET_TIMEOUT_MS), then fade out cleanly.
  const gateInitialLoad = () => {
    const bootEl = document.querySelector('[data-nav-skeleton-boot]');
    if (!bootEl) {
      cleanupBootFlag();
      return;
    }

    overlay = bootEl;
    const kind = classifyRoute(location.pathname);
    const items = collectCriticalImages(document, kind, location.search);
    const waiters = [];

    for (const { el, url } of items) {
      if (!(el instanceof HTMLImageElement)) continue;
      if (el.loading === 'lazy') el.loading = 'eager';
      waiters.push(waitForExistingImage(el, url));
    }
    if (document.fonts?.ready) waiters.push(document.fonts.ready.catch(() => {}));
    if (document.readyState !== 'complete') waiters.push(initialPageReady);

    const ac = new AbortController();
    initialAbort = ac;

    raceWithCap(waiters, { signal: ac.signal, timeoutMs: ASSET_TIMEOUT_MS }).then(async () => {
      if (initialAbort === ac) initialAbort = null;
      if (ac.signal.aborted) return;
      // Let the browser paint the initialized <main> underneath before lifting.
      await nextFrame();
      if (ac.signal.aborted) return;
      hideSkeleton(true);
    });
  };

  gateInitialLoad();

  // Must be registered after initNavCache() so it wraps the cached loader.
  document.addEventListener('astro:before-preparation', (ev) => {
    initialAbort?.abort();
    initialAbort = null;

    // If the SSR boot skeleton is still on screen when the user clicks a link,
    // convert it into a live navigation skeleton so there is zero blink.
    if (overlay && overlay.hasAttribute('data-nav-skeleton-boot')) {
      overlay.style.animation = 'none';
      overlay.classList.remove('nav-skeleton-boot');
      overlay.removeAttribute('data-nav-skeleton-boot');
      cleanupBootFlag();
    }

    const id = ++navSeq;
    activeNav = id;
    const inner = ev.loader;
    const tapWaitMs = consumeCardTapWait(ev.to?.href);

    ev.loader = async () => {
      // If a previous slow navigation (or boot) already shows a skeleton,
      // update it in place for the new destination rather than stacking.
      if (overlay && overlay.isConnected) {
        showSkeleton(ev.to);
      }

      const skeletonDelayMs = tapWaitMs > 0 ? Math.max(NAV_DELAY_MS, tapWaitMs + 70) : NAV_DELAY_MS;
      const timer = setTimeout(() => {
        if (activeNav === id && !ev.signal.aborted) {
          showSkeleton(ev.to);
        }
      }, skeletonDelayMs);

      const tapGate = tapWaitMs > 0 ? waitMs(tapWaitMs, ev.signal) : null;

      const onAbort = () => {
        if (activeNav === id) hideSkeleton(false);
      };
      ev.signal.addEventListener('abort', onAbort, { once: true });

      let succeeded = false;
      try {
        await inner();
        if (ev.newDocument === document) return; // The catalog updated in place.
        // Gate on the incoming page's critical first-screen images so the
        // page transitions cleanly once primary UI assets are decoded.
        // Keep-alive restores already hold live decoded <img> nodes in memory.
        if (!ev.signal.aborted && !ev.defaultPrevented && ev.newDocument && !ev.newDocument.__fpKeepAlive) {
          const kind = classifyRoute(ev.to?.pathname);
          const items = collectCriticalImages(ev.newDocument, kind, ev.to?.search);
          const uncached = [];
          for (const { el, url } of items) {
            if (el.getAttribute('loading') === 'lazy') el.setAttribute('loading', 'eager');
            if (!decodedUrls.has(url)) uncached.push(preloadImageUrl(url));
          }
          if (uncached.length) {
            await raceWithCap(uncached, { signal: ev.signal, timeoutMs: ASSET_TIMEOUT_MS });
          }
        }
        // Let a mobile card quick-tap press/rebound beat register before the
        // View Transition snapshots the outgoing page (runs in parallel with
        // fetch & image decode so slow routes pay zero extra latency).
        if (tapGate && !ev.signal.aborted && !ev.defaultPrevented) {
          await tapGate;
        }
        succeeded = true;
      } finally {
        clearTimeout(timer);
        ev.signal.removeEventListener('abort', onAbort);
        if ((!succeeded || ev.signal.aborted || ev.defaultPrevented) && activeNav === id) {
          hideSkeleton(false);
        }
      }
    };
  });

  // Never let a ClientRouter swap bring in the incoming page's SSR boot skeleton.
  // If this navigation went through a skeleton, force a non-directional fade
  // instead of a left/right directional slide (runs after PageTransition's listener).
  document.addEventListener('astro:before-swap', (ev) => {
    cleanupBootFlag();
    ev.newDocument.documentElement.classList.remove('fp-boot');
    ev.newDocument.querySelector('[data-nav-skeleton-boot]')?.remove();
    if (overlay && overlay.isConnected) {
      document.documentElement.dataset.vtDir = 'skeleton';
      ev.newDocument.documentElement.dataset.vtDir = 'skeleton';
    }
  });

  document.addEventListener('astro:page-load', () => {
    if (resolveInitialPageReady) {
      const done = resolveInitialPageReady;
      resolveInitialPageReady = null;
      done();
      return;
    }
    // Subsequent ClientRouter swaps replace document.body, removing any live
    // navigation overlay; drop our reference so detached nodes aren't retained.
    overlay = null;
  });
}
