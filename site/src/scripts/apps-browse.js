// Incremental chunked rendering for the /apps/ browse catalog.
// The first 24 cards are SSR'd directly in HTML for instant first paint & SEO;
// the rest live in a compact JSON payload and mount in 24-card batches via
// IntersectionObserver as the reader scrolls, keeping initial DOM size tiny
// while preserving natural document scrolling, sticky sidebar, and Keep-Alive.

import { ICON_SHIELD } from '../lib/icons.mjs';

const INITIAL_RENDER = 24;
const BATCH_SIZE = 48;
const LOOKAHEAD_PX = 1800;
const stateByGrid = new WeakMap();

function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

function fallbackInitials(name) {
  return (String(name || '').match(/[A-Za-z0-9]/g) ?? []).slice(0, 2).join('').toUpperCase();
}

export function renderCardHtml(app, baseHref, approvedLabel) {
  const href = `${baseHref}${encodeURIComponent(app.id)}/`;
  const iconHtml = app.i
    ? `<img class="app-icon h-16 w-16 shrink-0 object-contain" src="${escapeHtml(app.i)}" alt="" width="64" height="64" loading="lazy" decoding="async" />`
    : `<div class="grid h-16 w-16 shrink-0 place-items-center rounded-2xl bg-brand/12 text-base font-black text-brand" aria-hidden="true">${escapeHtml(fallbackInitials(app.f || app.n))}</div>`;
  const shieldHtml = app.a
    ? `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="13" height="13" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" class="-translate-y-[1.5px] shrink-0 text-brand" role="img" aria-label="${escapeHtml(approvedLabel)}"><title>${escapeHtml(approvedLabel)}</title>${ICON_SHIELD}</svg>`
    : '';
  const summaryHtml = app.s
    ? `<p class="mt-1 line-clamp-2 text-[13.5px] leading-snug text-muted">${escapeHtml(app.s)}</p>`
    : '';

  return `<a href="${escapeHtml(href)}" class="bento-card flex min-h-[6rem] items-center gap-4 rounded-2xl px-5 py-4" data-app-card data-name="${escapeHtml(app.n)}" data-section="${escapeHtml(app.c)}" data-approved="${app.a ? '1' : '0'}" data-updated="${escapeHtml(app.u)}" data-added="${escapeHtml(app.d)}" data-installs="${escapeHtml(app.in)}" data-stars="${escapeHtml(app.st)}">${iconHtml}<div class="min-w-0 flex-1"><h3 class="flex items-center gap-1.5 text-[15px] leading-tight font-bold tracking-tight text-ink"><span class="truncate">${escapeHtml(app.n)}</span>${shieldHtml}</h3>${summaryHtml}</div></a>`;
}

const DEFAULT_SORT = 'added';

function filterAndSort(allApps, section, mode) {
  const filtered = allApps.filter((a) =>
    section ? a.c === section : a.c !== 'extensions',
  );
  if (mode === 'added') {
    // Catalog JSON is already pre-sorted by `added` descending on the server.
    return filtered;
  }
  return filtered.sort((a, b) => {
    if (mode === 'name') return (a.n || '').localeCompare(b.n || '');
    if (mode === 'updated') return (b.u || '').localeCompare(a.u || '');
    if (mode === 'installs' || mode === 'stars') {
      const k = mode === 'installs' ? 'in' : 'st';
      const n = (x) => (x[k] === '' || x[k] === undefined ? -1 : Number(x[k]));
      const d = n(b) - n(a);
      return d || (a.n || '').localeCompare(b.n || '');
    }
    const f = (b.a ? 1 : 0) - (a.a ? 1 : 0);
    return f || (a.n || '').localeCompare(b.n || '');
  });
}

export function initBrowseCatalog({ signal } = {}) {
  const grid = document.querySelector('[data-browse-grid]');
  if (!(grid instanceof HTMLElement)) return false;

  const empty = document.querySelector('[data-empty]');
  const sentinel = document.querySelector('[data-browse-sentinel]');
  const sectionButtons = Array.from(document.querySelectorAll('[data-section-filter]'));
  const sortSel = document.querySelector('[data-sort]');
  const baseHref = grid.dataset.appBase || '/apps/';
  const approvedLabel = grid.dataset.approvedLabel || 'Approved';

  let state = stateByGrid.get(grid);
  if (!state) {
    let allApps = [];
    try {
      const raw = document.querySelector('[data-browse-catalog]')?.textContent;
      if (raw) allApps = JSON.parse(raw);
    } catch {}
    const initialRendered = grid.querySelectorAll('[data-app-card]').length;
    const defaultFiltered = filterAndSort(allApps, '', 'added');
    state = {
      allApps,
      section: '',
      sort: sortSel instanceof HTMLSelectElement ? sortSel.value || 'added' : 'added',
      filtered: defaultFiltered,
      rendered: initialRendered,
    };
    stateByGrid.set(grid, state);
  }

  let io = null;
  let idleHandle = null;
  let idleUsesRic = false;

  const syncSentinel = () => {
    if (sentinel instanceof HTMLElement) {
      sentinel.hidden = state.rendered >= state.filtered.length;
    }
  };

  const appendBatch = (count = BATCH_SIZE) => {
    if (state.rendered >= state.filtered.length) {
      syncSentinel();
      return false;
    }
    const nextEnd = Math.min(state.rendered + count, state.filtered.length);
    let html = '';
    for (let i = state.rendered; i < nextEnd; i++) {
      html += renderCardHtml(state.filtered[i], baseHref, approvedLabel);
    }
    grid.insertAdjacentHTML('beforeend', html);
    state.rendered = nextEnd;
    syncSentinel();
    return state.rendered < state.filtered.length;
  };

  // Synchronously maintain >= LOOKAHEAD_PX of rendered runway below the
  // viewport so even high-inertia trackpad flings never collide with the footer.
  const fillAhead = () => {
    if (signal?.aborted || !(sentinel instanceof HTMLElement) || sentinel.hidden) return;
    while (!sentinel.hidden && sentinel.getBoundingClientRect().top <= window.innerHeight + LOOKAHEAD_PX) {
      if (!appendBatch(BATCH_SIZE)) break;
    }
  };

  const scheduleIdleBuffer = () => {
    if (idleHandle !== null || state.rendered >= state.filtered.length) return;
    const run = () => {
      idleHandle = null;
      if (signal?.aborted) return;
      fillAhead();
    };
    if ('requestIdleCallback' in window) {
      idleUsesRic = true;
      idleHandle = requestIdleCallback(run, { timeout: 500 });
    } else {
      idleUsesRic = false;
      idleHandle = setTimeout(run, 200);
    }
  };

  const renderFresh = () => {
    state.filtered = filterAndSort(state.allApps, state.section, state.sort);
    const count = Math.min(INITIAL_RENDER, state.filtered.length);
    let html = '';
    for (let i = 0; i < count; i++) {
      html += renderCardHtml(state.filtered[i], baseHref, approvedLabel);
    }
    grid.innerHTML = html;
    state.rendered = count;
    if (empty instanceof HTMLElement) empty.hidden = state.filtered.length !== 0;
    syncSentinel();
    scheduleIdleBuffer();
  };

  const highlightSection = (slug) => {
    for (const b of sectionButtons) {
      b.classList.toggle('is-active', (b.dataset.sectionFilter || '') === slug);
    }
  };

  const applySection = (slug) => {
    highlightSection(slug);
    if (slug === state.section && state.rendered > 0) {
      if (empty instanceof HTMLElement) empty.hidden = state.filtered.length !== 0;
      syncSentinel();
      return;
    }
    state.section = slug;
    renderFresh();
  };

  const urlSection = () => new URLSearchParams(location.search).get('section') || '';
  // `?sort=` mirrors the sort dropdown so links from the home page tabs
  // (Popular / Approved / New / Updated) land on the matching order.
  const sortOptions = sortSel instanceof HTMLSelectElement ? Array.from(sortSel.options, (o) => o.value) : [];
  const urlSort = () => {
    const wanted = new URLSearchParams(location.search).get('sort') || '';
    return sortOptions.includes(wanted) ? wanted : DEFAULT_SORT;
  };
  const syncFromUrl = () => {
    const wantedSort = urlSort();
    if (wantedSort !== state.sort) {
      state.sort = wantedSort;
      if (sortSel instanceof HTMLSelectElement) sortSel.value = wantedSort;
      state.rendered = 0; // force applySection to re-render in the new order
    }
    const wanted = urlSection();
    const match = sectionButtons.find((b) => (b.dataset.sectionFilter || '') === wanted);
    applySection(match ? wanted : '');
  };

  for (const btn of sectionButtons) {
    btn.addEventListener(
      'click',
      () => {
        const slug = btn.dataset.sectionFilter || '';
        const changed = slug !== state.section;
        applySection(slug);
        if (changed && window.scrollY > 120) window.scrollTo({ top: 0, behavior: 'instant' });
        const url = new URL(location.href);
        if (slug) url.searchParams.set('section', slug);
        else url.searchParams.delete('section');
        if (url.href !== location.href) history.pushState({ section: slug }, '', url);
      },
      { signal },
    );
  }

  window.addEventListener('popstate', syncFromUrl, { signal });

  if (sortSel instanceof HTMLSelectElement) {
    sortSel.value = state.sort;
    sortSel.addEventListener(
      'change',
      () => {
        if (sortSel.value === state.sort) return;
        state.sort = sortSel.value;
        renderFresh();
        const url = new URL(location.href);
        if (state.sort === DEFAULT_SORT) url.searchParams.delete('sort');
        else url.searchParams.set('sort', state.sort);
        if (url.href !== location.href) history.replaceState(history.state, '', url);
        if (window.scrollY > 120) window.scrollTo({ top: 0, behavior: 'instant' });
      },
      { signal },
    );
  }

  // Sync URL filter (e.g. ?section=development) without touching SSR DOM on default /apps/.
  syncFromUrl();

  if (sentinel instanceof HTMLElement && typeof IntersectionObserver !== 'undefined') {
    io = new IntersectionObserver(
      (entries) => {
        if (entries.some((e) => e.isIntersecting)) fillAhead();
      },
      { rootMargin: `${LOOKAHEAD_PX}px 0px` },
    );
    io.observe(sentinel);
    window.addEventListener('scroll', fillAhead, { passive: true, signal });
    window.addEventListener('resize', fillAhead, { passive: true, signal });
    // After the View Transition settles, silently pre-fill the 1800px lookahead
    // buffer so the very first fast fling already has plenty of runway.
    scheduleIdleBuffer();
  } else {
    // Fallback for environments without IntersectionObserver: mount all remaining.
    while (appendBatch()) {}
  }

  signal?.addEventListener(
    'abort',
    () => {
      io?.disconnect();
      io = null;
      if (idleHandle !== null) {
        if (idleUsesRic && 'cancelIdleCallback' in window) cancelIdleCallback(idleHandle);
        else clearTimeout(idleHandle);
        idleHandle = null;
      }
    },
    { once: true },
  );

  return true;
}
