// Incremental chunked rendering for the /apps/ browse catalog.
// The first 24 cards are SSR'd directly in HTML for instant first paint & SEO;
// the rest live in a compact JSON payload and mount in 24-card batches via
// IntersectionObserver as the reader scrolls, keeping initial DOM size tiny
// while preserving natural document scrolling, sticky sidebar, and Keep-Alive.

import { navigate } from 'astro:transitions/client';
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

// An app is in a section when it is its own (`c`) or a subcategory adds it
// (`x`); a subcategory filter keeps the apps that list it (`b`). The payload
// comes in the page's default order (`presorted`, the select's
// data-default-sort), which is kept as is.
function filterAndSort(allApps, section, mode, sub = '', presorted = 'added') {
  const filtered = allApps.filter(
    (a) =>
      (section ? a.c === section || !!a.x?.includes(section) : a.c !== 'extensions') &&
      (!sub || !!a.b?.includes(sub)),
  );
  if (mode === presorted) return filtered;
  return filtered.sort((a, b) => {
    if (mode === 'added') return (b.d || '').localeCompare(a.d || '');
    if (mode === 'name') return (a.n || '').localeCompare(b.n || '');
    if (mode === 'updated') return (b.u || '').localeCompare(a.u || '');
    if (mode === 'installs' || mode === 'stars') {
      const k = mode === 'installs' ? 'in' : 'st';
      const n = (x) => (x[k] === '' || x[k] === undefined ? -1 : Number(x[k]));
      const d = n(b) - n(a);
      return d || (a.n || '').localeCompare(b.n || '');
    }
    return 0;
  });
}

export function initBrowseCatalog({ signal } = {}) {
  const grid = document.querySelector('[data-browse-grid]');
  if (!(grid instanceof HTMLElement)) return false;

  const empty = document.querySelector('[data-empty]');
  const sentinel = document.querySelector('[data-browse-sentinel]');
  const sectionButtons = Array.from(document.querySelectorAll('[data-section-filter]'));
  // Subcategory lists: the chip row above the grid (narrow screens) and the
  // list under the picked section in the sidebar (lg+). Both carry the same
  // buttons and stay in step.
  const subRows = Array.from(document.querySelectorAll('[data-subs], [data-side-subs]'));
  const rowSection = (row) => row.dataset.subs ?? row.dataset.sideSubs;
  const heading = document.querySelector('[data-apps-heading]');
  const categoryLabel = document.querySelector('[data-apps-cat-label]');
  const side = document.querySelector('[data-apps-sections]');

  // After a pick: bring the grid's top back into view if the page has been
  // scrolled down it, and scroll the sidebar (which scrolls on its own, lg+)
  // so the picked entry and the section's open subcategories show.
  const revealInSide = (el) => {
    if (!(side instanceof HTMLElement) || !(el instanceof HTMLElement) || side.scrollHeight <= side.clientHeight) return;
    const box = side.getBoundingClientRect();
    const r = el.getBoundingClientRect();
    if (r.bottom > box.bottom) side.scrollTop += r.bottom - box.bottom + 8;
    if (r.top < box.top) side.scrollTop -= box.top - r.top + 8;
  };
  const revealPick = (btn) => {
    if (window.scrollY > 120) window.scrollTo({ top: 0, behavior: 'instant' });
    const open = document.querySelector(`[data-side-subs="${CSS.escape(state.section)}"]`);
    if (open && !open.hidden) revealInSide(open);
    if (btn?.closest('[data-apps-sections]')) revealInSide(btn);
  };
  // The Sort menu: its items carry the orders; the button shows the picked one.
  const sortMenu = document.querySelector('[data-sort]');
  const sortItems = Array.from(document.querySelectorAll('[data-sort-option]'));
  const sortLabel = document.querySelector('[data-sort-label]');
  const armToggle = document.querySelector('[data-browse-arm]');
  const licenseBoxes = Array.from(document.querySelectorAll('[data-browse-license]'));
  const approvedToggle = document.querySelector('[data-browse-approved]');
  const filterCount = document.querySelector('[data-filter-count]');
  const clearBtn = document.querySelector('[data-filter-clear]');
  const baseHref = grid.dataset.appBase || '/apps/';
  const approvedLabel = grid.dataset.approvedLabel || 'Approved';
  const defaultSort = (sortMenu instanceof HTMLElement && sortMenu.dataset.defaultSort) || 'added';

  let state = stateByGrid.get(grid);
  if (!state) {
    let allApps = [];
    try {
      const raw = document.querySelector('[data-browse-catalog]')?.textContent;
      if (raw) allApps = JSON.parse(raw);
    } catch {}
    const initialRendered = grid.querySelectorAll('[data-app-card]').length;
    const defaultFiltered = filterAndSort(allApps, '', defaultSort, '', defaultSort);
    state = {
      allApps,
      matchingApps: allApps,
      arm: false,
      licenses: [],
      approved: false,
      section: '',
      sub: '',
      subsFolded: false,
      sort: defaultSort,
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
    state.filtered = filterAndSort(state.matchingApps, state.section, state.sort, state.sub, defaultSort);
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

  const syncCounts = () => {
    const sections = new Map();
    const subs = new Map();
    for (const app of state.matchingApps) {
      if (app.c !== 'extensions') sections.set('', (sections.get('') ?? 0) + 1);
      for (const slug of [app.c, ...(app.x ?? [])]) sections.set(slug, (sections.get(slug) ?? 0) + 1);
      for (const slug of app.b ?? []) subs.set(slug, (subs.get(slug) ?? 0) + 1);
    }
    for (const btn of sectionButtons) {
      const slug = btn.dataset.sectionFilter;
      const count = sections.get(slug) ?? 0;
      btn.querySelector('b').textContent = count;
      btn.disabled = !!slug && count === 0;
    }
    for (const row of subRows) {
      for (const btn of row.querySelectorAll('[data-sub-filter]')) {
        const slug = btn.dataset.subFilter;
        const count = (slug ? subs.get(slug) : sections.get(rowSection(row))) ?? 0;
        btn.querySelector('b').textContent = count;
        btn.disabled = !!slug && count === 0;
      }
    }
  };

  // Licenses are a multi-select: an app passes when it carries any ticked one.
  const syncFilterBadge = () => {
    const n = state.licenses.length + (state.arm ? 1 : 0) + (state.approved ? 1 : 0);
    if (filterCount instanceof HTMLElement) {
      filterCount.textContent = String(n);
      filterCount.hidden = n === 0;
    }
    if (clearBtn instanceof HTMLButtonElement) clearBtn.disabled = n === 0;
  };
  const readFilters = () => ({
    arm: armToggle.checked,
    licenses: licenseBoxes.filter((box) => box.checked).map((box) => box.value),
    approved: approvedToggle.checked,
  });
  const applyFilters = ({ arm, licenses, approved }) => {
    const same = arm === state.arm && approved === state.approved && licenses.join() === state.licenses.join();
    if (same) return false;
    Object.assign(state, { arm, licenses, approved });
    state.matchingApps = state.allApps.filter(
      (app) => (!arm || app.arm) && (!licenses.length || licenses.includes(app.l)) && (!approved || app.a),
    );
    syncCounts();
    syncFilterBadge();
    return true;
  };

  const syncSortMenu = () => {
    for (const item of sortItems) {
      const on = item.value === state.sort;
      item.setAttribute('aria-checked', String(on));
      if (on && sortLabel) sortLabel.textContent = item.textContent.trim();
    }
  };

  const highlightSection = (slug) => {
    for (const b of sectionButtons) {
      b.classList.toggle('is-active', (b.dataset.sectionFilter || '') === slug);
    }
  };

  // Only the picked section's row of subcategories shows, with `sub` lit.
  // Clicking the picked section again folds its sidebar list (`subsFolded`);
  // the chip row on narrow screens is not affected.
  const highlightSub = (section, sub) => {
    for (const row of subRows) {
      row.hidden = rowSection(row) !== section || (state.subsFolded && 'sideSubs' in row.dataset);
      for (const b of row.querySelectorAll('[data-sub-filter]')) {
        b.classList.toggle('is-active', (b.dataset.subFilter || '') === sub);
      }
    }
  };
  // A subcategory only counts inside its section's row: anything else is dropped.
  const validSub = (section, sub) =>
    !!sub && subRows.some((r) => rowSection(r) === section && r.querySelector(`[data-sub-filter="${CSS.escape(sub)}"]`));

  // The heading names what is shown: the section, and the subcategory when one
  // is picked, in the labels the sidebar already shows.
  const labelOf = (el) => el?.querySelector('span')?.textContent?.trim() || '';
  const syncHeading = (section, sub) => {
    if (!(heading instanceof HTMLElement)) return;
    const sec = labelOf(sectionButtons.find((b) => (b.dataset.sectionFilter || '') === section));
    if (categoryLabel && sec) categoryLabel.textContent = sec;
    const subBtn = sub ? document.querySelector(`[data-side-subs] [data-sub-filter="${CSS.escape(sub)}"]`) : null;
    const text = section ? [sec, labelOf(subBtn)].filter(Boolean).join(' › ') : '';
    heading.textContent = text || heading.dataset.all || heading.textContent;
  };

  const applySection = (slug, sub = '', refresh = false) => {
    sub = validSub(slug, sub) ? sub : '';
    highlightSection(slug);
    highlightSub(slug, sub);
    syncHeading(slug, sub);
    if (!refresh && slug === state.section && sub === state.sub && state.rendered > 0) {
      if (empty instanceof HTMLElement) empty.hidden = state.filtered.length !== 0;
      syncSentinel();
      return;
    }
    state.section = slug;
    state.sub = sub;
    renderFresh();
  };

  let pendingUrl;
  const updateUrl = async ({ replace = false } = {}) => {
    const url = new URL(location.href);
    const params = {
      section: state.section,
      sub: state.sub,
      arch: state.arm ? 'aarch64' : '',
      license: state.licenses.join(','),
      approved: state.approved ? '1' : '',
      sort: state.sort === defaultSort ? '' : state.sort,
    };
    for (const [key, value] of Object.entries(params)) {
      if (value) url.searchParams.set(key, value);
      else url.searchParams.delete(key);
    }
    if (url.href === (pendingUrl?.href ?? location.href)) return;
    pendingUrl = url;
    try {
      await navigate(url.href, { history: replace ? 'replace' : 'push' });
    } finally {
      if (pendingUrl === url) pendingUrl = undefined;
    }
  };

  const sortOptions = sortItems.map((item) => item.value);
  const syncFromUrl = () => {
    const params = new URLSearchParams(location.search);
    const sort = params.get('sort');
    const wantedSort = sortOptions.includes(sort) ? sort : defaultSort;
    const sortChanged = wantedSort !== state.sort;
    state.sort = wantedSort;
    syncSortMenu();

    armToggle.checked = params.get('arch') === 'aarch64';
    const licenses = (params.get('license') || '').split(',');
    for (const box of licenseBoxes) box.checked = licenses.includes(box.value);
    // Older home-page links used `sort=approved`.
    approvedToggle.checked = params.has('approved') ? params.get('approved') === '1' : sort === 'approved';
    const filtersChanged = applyFilters(readFilters());
    syncFilterBadge();

    const wanted = params.get('section') || '';
    const sub = params.get('sub') || '';
    const match = sectionButtons.find((b) => (b.dataset.sectionFilter || '') === wanted);
    if (wanted !== state.section || sub) state.subsFolded = false;
    applySection(match ? wanted : '', match ? sub : '', sortChanged || filtersChanged);
    const open = document.querySelector(`[data-side-subs="${CSS.escape(state.section)}"]`);
    if (open && !open.hidden) revealInSide(open);
    revealInSide(match);
  };

  for (const btn of sectionButtons) {
    btn.addEventListener(
      'click',
      () => {
        const slug = btn.dataset.sectionFilter || '';
        const changed = slug !== state.section || state.sub !== '';
        // A second click on the picked section folds its subcategories (back
        // to the whole section) or unfolds them; a new section opens unfolded.
        state.subsFolded = slug === state.section ? !state.subsFolded : false;
        applySection(slug);
        if (changed) revealPick(btn);
        updateUrl();
      },
      { signal },
    );
  }

  for (const row of subRows) {
    for (const btn of row.querySelectorAll('[data-sub-filter]')) {
      btn.addEventListener(
        'click',
        () => {
          const sub = btn.dataset.subFilter || '';
          const changed = sub !== state.sub;
          applySection(state.section, sub);
          if (changed) revealPick(btn);
          updateUrl();
        },
        { signal },
      );
    }
  }

  window.addEventListener('popstate', syncFromUrl, { signal });

  const onFiltersChanged = () => {
    if (!applyFilters(readFilters())) return;
    renderFresh();
    updateUrl();
    if (window.scrollY > 120) window.scrollTo({ top: 0, behavior: 'instant' });
  };
  for (const control of [armToggle, approvedToggle, ...licenseBoxes]) {
    control.addEventListener('change', onFiltersChanged, { signal });
  }
  clearBtn?.addEventListener(
    'click',
    () => {
      for (const box of [armToggle, approvedToggle, ...licenseBoxes]) box.checked = false;
      onFiltersChanged();
    },
    { signal },
  );

  for (const item of sortItems) {
    item.addEventListener(
      'click',
      () => {
        if (item.value === state.sort) return;
        state.sort = item.value;
        syncSortMenu();
        renderFresh();
        updateUrl({ replace: true });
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
