// On-demand chunked rendering for the home page catalog section (`/`).
// SSR emits only the first 15 cards (5 desktop rows) instead of 400+ hidden
// <AppCard> DOM trees, cutting the home page's initial HTML & live DOM node count
// by ~85% so both cold loads and Keep-Alive returns stay instant.
import { renderCardHtml } from './apps-browse.js';

const FOLD_ROWS = 5;
const METRIC_KEY = 'catalogMetric';
const stateByGrid = new WeakMap();

function columnsOf(grid) {
  const style = getComputedStyle(grid);
  const n = Number.parseInt(style.getPropertyValue('--cols'), 10);
  if (n > 0) return n;
  const tracks = style.gridTemplateColumns;
  return tracks === 'none' ? 1 : tracks.split(' ').filter(Boolean).length;
}

function inWindow(app, field, days, now) {
  if (!field) return true;
  const raw = field === 'added' ? app.d : field === 'updated' ? app.u : '';
  const t = Date.parse(raw || '');
  return Number.isFinite(t) && now - t <= days * 86400000;
}

function filterAndSort(allApps, { approvedOnly, windowField, windowDays, sortMode }) {
  const now = Date.now();
  const filtered = allApps.filter(
    (a) => (!approvedOnly || a.a === 1) && inWindow(a, windowField, windowDays, now),
  );
  return filtered.sort((a, b) => {
    if (sortMode === 'name') return (a.n || '').localeCompare(b.n || '');
    if (sortMode === 'updated') return (b.u || '').localeCompare(a.u || '');
    if (sortMode === 'added') return (b.d || '').localeCompare(a.d || '');
    if (sortMode === 'installs' || sortMode === 'stars') {
      const k = sortMode === 'installs' ? 'in' : 'st';
      const n = (x) => (x[k] === '' || x[k] === undefined ? -1 : Number(x[k]));
      const d = n(b) - n(a);
      return d || (a.n || '').localeCompare(b.n || '');
    }
    const f = (b.a ? 1 : 0) - (a.a ? 1 : 0);
    return f || (a.n || '').localeCompare(b.n || '');
  });
}

export function initHomeCatalog({ signal } = {}) {
  const grid = document.querySelector('[data-home-grid]');
  if (!(grid instanceof HTMLElement)) return false;

  const empty = document.querySelector('[data-empty]');
  const moreBtn = document.querySelector('[data-more]');
  const sortTabs = Array.from(document.querySelectorAll('[data-sort-tab]'));
  const metricBtns = Array.from(document.querySelectorAll('[data-metric]'));
  const metricGroup = document.querySelector('[data-metric-group]');
  const segGroups = Array.from(document.querySelectorAll('[data-seg-group]'));
  const collectionsPanel = document.querySelector('[data-collections-panel]');
  const collectionRows = Array.from(
    collectionsPanel?.querySelectorAll('[data-collection-row]') ?? [],
  );
  const moreCollectionsBtn = collectionsPanel?.querySelector('[data-more-collections]');
  const collectionStep = Number(collectionsPanel?.dataset.foldStep) || collectionRows.length;

  const baseHref = grid.dataset.appBase || '/apps/';
  const approvedLabel = grid.dataset.approvedLabel || 'Approved';
  const metrics = metricBtns.map((b) => b.dataset.metric || '');
  const defaultMetric = metrics[0] || 'added';

  let state = stateByGrid.get(grid);
  const restored = Boolean(state);

  if (!state) {
    let allApps = [];
    try {
      const raw = document.querySelector('[data-home-catalog]')?.textContent;
      if (raw) allApps = JSON.parse(raw);
    } catch {}

    let savedMetric = new URLSearchParams(location.search).get('by') || '';
    if (!savedMetric) {
      try { savedMetric = localStorage.getItem(METRIC_KEY) || ''; } catch {}
    }
    const metric = metrics.includes(savedMetric) ? savedMetric : defaultMetric;
    const initialTab = sortTabs.find((t) => t.classList.contains('is-active')) || sortTabs[0];
    const ssrCount = grid.querySelectorAll('[data-app-card]').length;

    state = {
      allApps,
      metric,
      tabMode: initialTab?.dataset.sortTab || 'popular',
      approvedOnly: initialTab?.dataset.sortTab === 'approved',
      windowField: initialTab?.dataset.windowField || '',
      windowDays: Number(initialTab?.dataset.windowDays) || 0,
      showCollections: initialTab?.dataset.sortTab === 'collections',
      foldRows: FOLD_ROWS,
      foldCols: 3,
      filtered: allApps,
      rendered: ssrCount,
      ssrDefault: metric === defaultMetric && (initialTab?.dataset.sortTab || 'popular') === (sortTabs[0]?.dataset.sortTab || 'popular'),
    };
    stateByGrid.set(grid, state);
  }

  const syncSegThumbs = ({ animate = true } = {}) => {
    for (const group of segGroups) {
      if (!(group instanceof HTMLElement) || group.hidden) continue;
      const thumb = group.querySelector('[data-seg-thumb]');
      const active = group.querySelector('.seg.is-active');
      if (!(thumb instanceof HTMLElement) || !(active instanceof HTMLElement)) continue;
      const w = active.offsetWidth;
      const h = active.offsetHeight;
      if (w <= 0 || h <= 0) continue;
      if (!animate) thumb.classList.remove('is-animated');
      thumb.style.left = `${active.offsetLeft}px`;
      thumb.style.top = `${active.offsetTop}px`;
      thumb.style.width = `${w}px`;
      thumb.style.height = `${h}px`;
      if (!group.hasAttribute('data-seg-ready')) {
        group.setAttribute('data-seg-ready', '');
        requestAnimationFrame(() => {
          if (!signal?.aborted) thumb.classList.add('is-animated');
        });
      } else if (!animate) {
        requestAnimationFrame(() => {
          if (!signal?.aborted) thumb.classList.add('is-animated');
        });
      }
    }
  };

  // Carry the active tab's sort or approval filter into the apps page.
  const appsLinks = Array.from(document.querySelectorAll('[data-apps-link]'));
  const appsSort = () => {
    if (state.tabMode === 'popular') return state.metric;
    if (state.tabMode === 'added' || state.tabMode === 'updated') return state.tabMode;
    return ''; // Approved and Collections use the apps page default order
  };
  const syncAppsLinks = () => {
    const sort = appsSort();
    for (const link of appsLinks) {
      if (!(link instanceof HTMLAnchorElement)) continue;
      const url = new URL(link.dataset.appsLink || link.href, location.href);
      if (sort) url.searchParams.set('sort', sort);
      else url.searchParams.delete('sort');
      if (state.approvedOnly) url.searchParams.set('approved', '1');
      else url.searchParams.delete('approved');
      link.href = url.pathname + url.search;
    }
  };

  const syncButtons = () => {
    for (const b of metricBtns) {
      const on = b.dataset.metric === state.metric;
      b.classList.toggle('is-active', on);
      b.setAttribute('aria-checked', String(on));
    }
    if (metricGroup instanceof HTMLElement) {
      metricGroup.hidden = state.showCollections || !!state.windowField;
    }
    if (collectionsPanel instanceof HTMLElement) {
      collectionsPanel.hidden = !state.showCollections;
    }
    grid.hidden = state.showCollections;
    if (empty instanceof HTMLElement) {
      empty.hidden = state.showCollections || state.filtered.length !== 0;
    }
    if (moreBtn instanceof HTMLElement) {
      moreBtn.hidden = state.showCollections;
    }
    syncAppsLinks();
    syncSegThumbs();
  };

  const renderCount = (targetCount, { appendOnly = false } = {}) => {
    const clamped = Math.min(targetCount, state.filtered.length);
    if (appendOnly && clamped >= state.rendered) {
      if (clamped > state.rendered) {
        let html = '';
        for (let i = state.rendered; i < clamped; i++) {
          html += renderCardHtml(state.filtered[i], baseHref, approvedLabel);
        }
        grid.insertAdjacentHTML('beforeend', html);
        state.rendered = clamped;
      }
      syncButtons();
      return;
    }
    let html = '';
    for (let i = 0; i < clamped; i++) {
      html += renderCardHtml(state.filtered[i], baseHref, approvedLabel);
    }
    grid.innerHTML = html;
    state.rendered = clamped;
    syncButtons();
  };

  const rebuild = () => {
    state.foldCols = columnsOf(grid);
    if (state.showCollections) {
      syncButtons();
      return;
    }
    state.filtered = filterAndSort(state.allApps, {
      approvedOnly: state.approvedOnly,
      windowField: state.windowField,
      windowDays: state.windowDays,
      sortMode: state.windowField || state.metric,
    });
    renderCount(state.foldCols * state.foldRows);
  };

  const selectTab = (tab) => {
    for (const t of sortTabs) {
      t.classList.toggle('is-active', t === tab);
      t.setAttribute('aria-selected', String(t === tab));
    }
    state.tabMode = tab.dataset.sortTab || 'popular';
    state.showCollections = state.tabMode === 'collections';
    state.windowField = state.showCollections ? '' : tab.dataset.windowField || '';
    state.windowDays = state.showCollections ? 0 : Number(tab.dataset.windowDays) || 0;
    state.approvedOnly = state.tabMode === 'approved';
    state.foldRows = FOLD_ROWS;
    rebuild();
  };

  for (const tab of sortTabs) {
    tab.addEventListener('click', () => selectTab(tab), { signal });
  }

  for (const btn of metricBtns) {
    btn.addEventListener(
      'click',
      () => {
        state.metric = btn.dataset.metric || state.metric;
        try { localStorage.setItem(METRIC_KEY, state.metric); } catch {}
        const url = new URL(location.href);
        if (state.metric === defaultMetric) url.searchParams.delete('by');
        else url.searchParams.set('by', state.metric);
        if (url.href !== location.href) history.replaceState(history.state, '', url);
        state.foldRows = FOLD_ROWS;
        rebuild();
      },
      { signal },
    );
  }

  moreCollectionsBtn?.addEventListener(
    'click',
    () => {
      const next = collectionRows.filter((row) => row.hidden).slice(0, collectionStep);
      for (const row of next) row.hidden = false;
      moreCollectionsBtn.hidden = collectionRows.every((row) => !row.hidden);
    },
    { signal },
  );

  let segRo = null;
  if (typeof ResizeObserver !== 'undefined' && segGroups.length) {
    segRo = new ResizeObserver(() => syncSegThumbs({ animate: false }));
    for (const g of segGroups) segRo.observe(g);
    signal?.addEventListener('abort', () => segRo?.disconnect(), { once: true });
  }

  window.addEventListener(
    'resize',
    () => {
      syncSegThumbs({ animate: false });
      if (state.showCollections) return;
      const nextCols = columnsOf(grid);
      if (nextCols !== state.foldCols) {
        state.foldCols = nextCols;
        renderCount(state.foldCols * state.foldRows, { appendOnly: state.foldCols * state.foldRows >= state.rendered });
      }
    },
    { signal },
  );

  if (restored) {
    // Keep-Alive restore: live DOM already matches state — zero DOM writes!
    syncButtons();
  } else {
    state.foldCols = columnsOf(grid);
    if (state.ssrDefault && state.foldCols * state.foldRows === state.rendered) {
      // Initial SSR already rendered the exact 15-card default slice — zero DOM writes!
      syncButtons();
    } else {
      rebuild();
    }
  }

  return true;
}
