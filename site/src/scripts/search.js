import { ICON_BOOK_TEXT, ICONS } from '../lib/icons.mjs';
import { acquireScrollLock } from './scroll-lock.js';

// Header type-ahead: results drop out of the search box itself, on every page.
//
// The catalog is small (tens of apps), so the whole index ships as one JSON
// file and every keystroke is a linear scan in the browser — no search service,
// which is what a static site can afford. The index is fetched on first use and
// then lives in a module-level promise, so it is paid for once per session.
//
// Matching is token-AND over whitespace: every token must hit *something* on an
// app — name, id, tags, keywords, summary, or the app's category — so a second word
// narrows the set instead of widening it. Because a category name is part of
// the haystack and scores near the top, typing "ai" lists the whole AI section
// (plus the category itself as a jump target), and adding "claude" cuts that
// down to the handful of apps that match both.
//
// The summary counts as much as anything else, deliberately: what an app *does*
// ("torrent", "markdown", "screenshot") is often nowhere in its name, and
// people search for the thing, not the brand. A token that matches nothing
// literally falls back to a subsequence match — which forgives "vscd" for
// "VSCode" and "editr" for "editor" — but only against single words, never
// across a whole sentence, since any four letters appear in order somewhere in
// a long enough string and that would match everything.

const APP_LIMIT = 8; // rows before the panel starts saying "+N more"
const CATEGORY_LIMIT = 3;
const DOC_LIMIT = 4;
const DOC_LIMIT_ONLY = 8;

const escapeHtml = (s) =>
  String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const fill = (tpl, vars) =>
  Object.entries(vars).reduce((out, [k, v]) => out.split(`{${k}}`).join(String(v)), tpl);

/**
 * fzf-ish subsequence score: every needle character must appear in order.
 * Consecutive hits and word starts are worth more, so "vsc" ranks "VSCode"
 * above a name where the same letters are scattered. -1 means no match.
 */
function subsequence(hay, needle) {
  let n = 0;
  let score = 0;
  let streak = 0;
  for (let h = 0; h < hay.length && n < needle.length; h++) {
    if (hay[h] !== needle[n]) {
      streak = 0;
      continue;
    }
    streak++;
    score += 1 + streak;
    if (h === 0 || /[\s\-_.]/.test(hay[h - 1])) score += 2;
    n++;
  }
  return n === needle.length ? score : -1;
}

/** True when `tok` starts a word inside `hay` ("code" in "Visual Studio Code"). */
const wordStart = (hay, tok) => new RegExp(`(^|[\\s\\-_.])${escapeRe(tok)}`).test(hay);
const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Words of a lowercased string, for per-word fuzzy matching. */
const wordsOf = (text) => text.split(/[^a-z0-9]+/).filter(Boolean);

/**
 * Best subsequence score of `tok` against any single word, so a typo is
 * forgiven inside a word without the match smearing across a sentence. The
 * token has to cover at least half the word: without that, "ledg" matches
 * "know(l)e(dg)ebase" and every other long word that happens to contain those
 * letters in order.
 */
function fuzzyWords(words, tok) {
  let best = -1;
  for (const word of words) {
    if (word.length < 3 || tok.length * 2 < word.length) continue;
    const score = subsequence(word, tok);
    if (score > best) best = score;
  }
  return best;
}

/**
 * How well one token matches one app. 0 means "not at all", which drops the app
 * from the results entirely (tokens are ANDed). The tiers are what decides
 * ordering, so they are deliberately far apart: an exact name beats a category,
 * a category beats a summary mention, and a fuzzy hit sits below all of them.
 */
function scoreToken(app, tok) {
  let best = 0;
  const bump = (n) => {
    if (n > best) best = n;
  };

  if (app.nameL === tok) bump(1000);
  else if (app.nameL.startsWith(tok)) bump(400);
  else if (wordStart(app.nameL, tok)) bump(300);
  else if (app.nameL.includes(tok)) bump(200);

  // A category hit ranks just under a name hit: it is how "ai" pulls up the
  // whole section rather than only the apps with "ai" in their name.
  if (app.sectionL === tok || app.categoryL === tok) bump(260);
  else if (app.categoryL.startsWith(tok) || app.sectionL.startsWith(tok)) bump(180);

  for (const tag of app.tagsL) {
    if (tag === tok) bump(240);
    else if (tag.startsWith(tok)) bump(160);
    else if (tag.includes(tok)) bump(110);
  }

  // Upstream's search keywords (.desktop Keywords=, metainfo <keywords>): what
  // people type to find the app, so a step under our own tags and over the
  // summary. Mid-word hits need three letters, as with the summary.
  for (const kw of app.keywordsL) {
    if (kw === tok) bump(200);
    else if (kw.startsWith(tok)) bump(140);
    else if (tok.length >= 3 && kw.includes(tok)) bump(90);
  }

  // The id only counts on a word start: it is dotted reverse-DNS, and its
  // middle is vendor boilerplate nobody searches for.
  if (wordStart(app.idL, tok)) bump(120);

  // What the app says it does. A word start ("a *markdown* editor") is worth
  // more than a token buried mid-word, which is how a two-letter token like
  // "ai" reaches "pl(ai)n-text accounting" — real, but weak.
  if (wordStart(app.summaryL, tok)) bump(95);
  else if (tok.length >= 3 && app.summaryL.includes(tok)) bump(60);

  if (best) return best;

  // Fuzzy is the last resort and needs something to go on: two-letter tokens
  // are a subsequence of almost anything, so they stay literal.
  if (tok.length >= 3) {
    const byName = subsequence(app.nameL, tok);
    if (byName >= 0) bump(40 + byName);
    const byTag = fuzzyWords(app.tagsL, tok);
    if (byTag >= 0) bump(30 + byTag);
    const byKeyword = fuzzyWords(app.keywordsL, tok);
    if (byKeyword >= 0) bump(25 + byKeyword);
    const bySummary = fuzzyWords(app.summaryWords, tok);
    if (bySummary >= 0) bump(20 + bySummary);
    const byId = fuzzyWords(app.idWords, tok);
    if (byId >= 0) bump(15 + byId);
  }
  return best;
}

/**
 * Precompute the lowercase fields every keystroke would otherwise recompute,
 * and derive the category list (with counts) from the apps themselves, so the
 * dropdown only ever offers sections that actually have something in them.
 * `sections` maps a section slug to its label in the reader's language.
 * `lang` picks the name shown from an app's `names` (translations upstream
 * ships, keyed by site locale); its other names are matched like tags, so
 * "WeCom" still finds 企业微信 on the Chinese site and the other way round.
 */
export function buildIndex(apps, sections = {}, docs = [], lang = '') {
  const label = (slug) => sections[slug] || slug;
  const list = apps.map((a) => {
    const name = (lang && a.names?.[lang]) || a.name;
    const otherNames = [a.name, ...Object.values(a.names || {})].filter((n) => n && n !== name);
    return { ...a, name, tags: [...(a.tags || []), ...otherNames] };
  }).map((a) => ({
    ...a,
    label: label(a.section),
    sections: [...new Set([a.section, ...(a.sections || [])])],
    arches: [...new Set(a.arches || [])],
    nameL: a.name.toLowerCase(),
    idL: a.id.toLowerCase(),
    summaryL: (a.summary || '').toLowerCase(),
    sectionL: a.section.toLowerCase(),
    categoryL: label(a.section).toLowerCase(),
    tagsL: (a.tags || []).map((tag) => tag.toLowerCase()),
    keywordsL: (a.keywords || []).map((kw) => kw.toLowerCase()),
    summaryWords: wordsOf((a.summary || '').toLowerCase()),
    idWords: wordsOf(a.id.toLowerCase()),
  }));

  const counts = new Map();
  for (const app of list) counts.set(app.section, (counts.get(app.section) || 0) + 1);
  const categories = [...counts].map(([slug, n]) => ({
    slug,
    n,
    label: label(slug),
    labelL: label(slug).toLowerCase(),
  }));

  const docList = (docs || []).map((d) => ({
    ...d,
    titleL: (d.title || '').toLowerCase(),
    sectionL: (d.section || '').toLowerCase(),
    slugL: (d.slug || '').toLowerCase(),
    descL: (d.description || '').toLowerCase(),
    headingsL: (d.headings || []).map((h) => h.toLowerCase()),
    bodyL: (d.body || '').toLowerCase(),
    titleWords: wordsOf((d.title || '').toLowerCase()),
  }));

  const sorts = {
    relevance: true,
    stars: list.some((app) => typeof app.stars === 'number'),
    installs: list.some((app) => typeof app.installs === 'number'),
  };
  return { apps: list, categories, docs: docList, sorts };
}

const FILTER_GROUPS = ['categories', 'license', 'arches'];
const filterValues = (app) => ({
  categories: app.sections,
  license: app.license ? [app.license] : [],
  arches: app.arches,
});

export function filterAppHits(hits, selected, sort = 'relevance') {
  const counts = Object.fromEntries(FILTER_GROUPS.map((group) => [group, new Map()]));
  const apps = [];
  for (const hit of hits) {
    const values = filterValues(hit.app);
    const misses = FILTER_GROUPS.filter((group) =>
      selected[group]?.size && !values[group].some((value) => selected[group].has(value)),
    );
    if (!misses.length) apps.push(hit);
    // Count each option against the query and selections in the other groups.
    for (const group of FILTER_GROUPS) {
      if (misses.length && (misses.length !== 1 || misses[0] !== group)) continue;
      for (const value of values[group]) {
        counts[group].set(value, (counts[group].get(value) || 0) + 1);
      }
    }
  }
  if (sort === 'stars' || sort === 'installs') {
    const count = (app) => (typeof app[sort] === 'number' ? app[sort] : -1);
    apps.sort((a, b) => count(b.app) - count(a.app) || a.app.name.localeCompare(b.app.name));
  }
  return { apps, counts };
}

export function clearSearchFilters(selected, options) {
  for (const group of FILTER_GROUPS) selected[group].clear();
  for (const { checkbox } of options) checkbox.checked = false;
}

function scoreDocToken(doc, tok) {
  let best = 0;
  const bump = (n) => {
    if (n > best) best = n;
  };

  if (doc.titleL === tok) bump(900);
  else if (doc.titleL.startsWith(tok)) bump(420);
  else if (wordStart(doc.titleL, tok)) bump(320);
  else if (doc.titleL.includes(tok)) bump(220);

  if (doc.sectionL === tok) bump(200);
  else if (doc.sectionL.includes(tok)) bump(130);

  for (const h of doc.headingsL) {
    if (h === tok) bump(280);
    else if (wordStart(h, tok)) bump(210);
    else if (h.includes(tok)) bump(150);
  }

  if (wordStart(doc.descL, tok)) bump(120);
  else if (doc.descL.includes(tok)) bump(85);

  if (wordStart(doc.slugL, tok)) bump(110);

  if (wordStart(doc.bodyL, tok)) bump(75);
  else if (tok.length >= 2 && doc.bodyL.includes(tok)) bump(45);

  if (best) return best;

  if (tok.length >= 3) {
    const byTitle = fuzzyWords(doc.titleWords, tok);
    if (byTitle >= 0) bump(35 + byTitle);
  }
  return best;
}

function docSnippet(doc, tokens) {
  // Prefer a matching heading if the hit came from a section inside the doc.
  for (let i = 0; i < doc.headingsL.length; i++) {
    if (tokens.some((tok) => doc.headingsL[i].includes(tok))) {
      return doc.headings[i];
    }
  }
  if (doc.description && tokens.some((tok) => doc.descL.includes(tok))) {
    return doc.description;
  }
  // Extract a short contextual slice from body around the first matched token.
  for (const tok of tokens) {
    const idx = doc.bodyL.indexOf(tok);
    if (idx >= 0) {
      const start = Math.max(0, idx - 36);
      const end = Math.min(doc.body.length, idx + 96);
      const prefix = start > 0 ? '…' : '';
      const suffix = end < doc.body.length ? '…' : '';
      return `${prefix}${doc.body.slice(start, end).trim()}${suffix}`;
    }
  }
  return doc.description || '';
}

function matchDocs(docs, tokens) {
  if (!docs?.length) return [];
  const hits = [];
  for (const doc of docs) {
    let total = 0;
    for (const tok of tokens) {
      const score = scoreDocToken(doc, tok);
      if (!score) {
        total = 0;
        break;
      }
      total += score;
    }
    if (total) hits.push({ doc, score: total, snippet: docSnippet(doc, tokens) });
  }
  return hits.sort((a, b) => b.score - a.score || a.doc.title.localeCompare(b.doc.title));
}

/** Everything one query turns into: its tokens, matching categories, ranked apps, and ranked docs. */
export function runQuery(index, raw) {
  const tokens = raw.trim().toLowerCase().split(/\s+/).filter(Boolean);
  if (!tokens.length) return { tokens, categories: [], apps: [], docs: [] };

  const hits = [];
  for (const app of index.apps) {
    let total = 0;
    for (const tok of tokens) {
      const score = scoreToken(app, tok);
      if (!score) {
        total = 0;
        break;
      }
      total += score;
    }
    if (total) hits.push({ app, score: total });
  }
  hits.sort((a, b) => b.score - a.score || a.app.name.localeCompare(b.app.name));

  return {
    tokens,
    categories: matchCategories(index.categories, tokens),
    apps: hits,
    docs: matchDocs(index.docs, tokens),
  };
}

/** Categories a token names outright — the "type `ai`, get the AI section" path. */
function matchCategories(categories, tokens) {
  const hits = [];
  for (const cat of categories) {
    let score = 0;
    for (const tok of tokens) {
      if (cat.labelL === tok || cat.slug === tok) score = Math.max(score, 300);
      else if (cat.labelL.startsWith(tok) || cat.slug.startsWith(tok)) score = Math.max(score, 200);
      else if (cat.labelL.includes(tok)) score = Math.max(score, 120);
    }
    if (score) hits.push({ ...cat, score });
  }
  return hits.sort((a, b) => b.score - a.score || b.n - a.n).slice(0, CATEGORY_LIMIT);
}

/** Wrap every occurrence of any token in `text` so matches read at a glance. */
function highlight(text, tokens) {
  const lower = text.toLowerCase();
  const spans = [];
  for (const tok of tokens) {
    let from = 0;
    for (;;) {
      const at = lower.indexOf(tok, from);
      if (at === -1) break;
      spans.push([at, at + tok.length]);
      from = at + tok.length;
    }
  }
  if (!spans.length) return escapeHtml(text);

  spans.sort((a, b) => a[0] - b[0]);
  const merged = [];
  for (const span of spans) {
    const last = merged[merged.length - 1];
    if (last && span[0] <= last[1]) last[1] = Math.max(last[1], span[1]);
    else merged.push([...span]);
  }

  let out = '';
  let at = 0;
  for (const [start, end] of merged) {
    out += `${escapeHtml(text.slice(at, start))}<b class="font-semibold text-brand">${escapeHtml(
      text.slice(start, end),
    )}</b>`;
    at = end;
  }
  return out + escapeHtml(text.slice(at));
}

/**
 * The keywords that explain a hit the row would not otherwise show: for each
 * token found in neither the name nor the summary, the keywords it matches
 * literally (a fuzzy-only hit has nothing to highlight). At most `limit`.
 */
export function matchedKeywords(app, tokens, limit = 2) {
  const unseen = tokens.filter((tok) => !app.nameL.includes(tok) && !app.summaryL.includes(tok));
  if (!unseen.length) return [];
  return (app.keywords || [])
    .filter((kw, i) => {
      const kwL = app.keywordsL[i];
      return unseen.some((tok) => kwL.startsWith(tok) || (tok.length >= 3 && kwL.includes(tok)));
    })
    .slice(0, limit);
}

/** A row's second line: the keywords that matched, then the summary. */
function summaryLine(app, tokens, cls) {
  const chips = matchedKeywords(app, tokens)
    .map((kw) => `<span class="shrink-0 rounded-md bg-surface px-1.5 py-px text-[11px] leading-snug">${highlight(kw, tokens)}</span>`)
    .join('');
  const summary = highlight(app.summary, tokens);
  if (!chips) return `<span class="block truncate ${cls}">${summary}</span>`;
  return `<span class="flex min-w-0 items-center gap-1 ${cls}">${chips}<span class="min-w-0 truncate">${summary}</span></span>`;
}

let cachedAppsPromise = null;
const cachedDocsPromises = new Map();

function fetchCatalogApps() {
  if (!cachedAppsPromise) {
    cachedAppsPromise = fetch('/search-index.json')
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .catch(() => {
        cachedAppsPromise = null;
        return null;
      });
  }
  return cachedAppsPromise;
}

function fetchDocsIndex(base) {
  const url = `${base}docs-index.json`;
  if (!cachedDocsPromises.has(url)) {
    const p = fetch(url)
      .then((r) => (r.ok ? r.json() : []))
      .catch(() => {
        cachedDocsPromises.delete(url);
        return [];
      });
    cachedDocsPromises.set(url, p);
  }
  return cachedDocsPromises.get(url);
}

const VROW_H = 60; // virtual modal row slot height (px); card height is VROW_H - 4
const VLIST_PAD_Y = 8;
const VOVERSCAN = 6;
const MODAL_OPEN_EASE = 'cubic-bezier(0.22, 1, 0.36, 1)';
const MODAL_CLOSE_EASE = 'cubic-bezier(0.4, 0, 0.2, 1)';

const svgIcon = (paths, size = 16, cls = '', strokeWidth = 2) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="${size}" height="${size}" fill="none" stroke="currentColor" stroke-width="${strokeWidth}" stroke-linecap="round" stroke-linejoin="round"${cls ? ` class="${cls}"` : ''} aria-hidden="true">${paths}</svg>`;

export function initSearch(strings, { signal } = {}) {
  const root = document.querySelector('[data-search-root]');
  const input = document.querySelector('[data-search]');
  const panel = document.querySelector('[data-search-panel]');
  const body = panel?.querySelector('[data-search-body]') || panel;
  const advancedBtn = root?.querySelector('[data-search-advanced]');
  const clearBtn = root?.querySelector('[data-search-clear]');
  if (!root || !input || !panel || !body) return;

  // Locale-dependent bits the index itself cannot carry: the category labels in
  // the reader's language, and the path prefix their pages live under.
  let meta = { base: '/', sections: {} };
  try {
    meta = { ...meta, ...JSON.parse(document.querySelector('[data-search-meta]')?.textContent || '{}') };
  } catch {}
  const appPath = (id) => `${meta.base}apps/${id}/`;
  const categoryPath = (slug) => `${meta.base}apps/?section=${encodeURIComponent(slug)}`;
  const docPath = (slug) => (slug ? `${meta.base}docs/${slug}/` : `${meta.base}docs/`);
  const onDocsPage = /(?:^|\/)docs(?:\/|$)/.test(location.pathname);

  let index = null;
  let loading = null;
  let rows = [];
  let active = -1;
  let isOpen = false;

  const syncClear = () => {
    const hasValue = input.value.length > 0;
    if (clearBtn) clearBtn.hidden = !hasValue;
    if (advancedBtn) advancedBtn.hidden = hasValue;
  };

  // One fetch per session across SPA navigations; a failure clears the shared
  // promise so the next keystroke retries rather than wedging the box.
  function load() {
    if (index) return Promise.resolve(index);
    if (!loading) {
      // Docs are searched only from the docs: someone looking for an app gets
      // nothing from a packaging guide that happens to mention the word.
      const docs = onDocsPage ? fetchDocsIndex(meta.base) : Promise.resolve([]);
      loading = Promise.all([fetchCatalogApps(), docs]).then(([apps, docs]) => {
        if (!apps) {
          loading = null;
          return null;
        }
        index = buildIndex(apps, meta.sections, docs || [], meta.lang);
        return index;
      });
    }
    return loading;
  }

  function openPanel() {
    isOpen = true;
    panel.classList.add('is-open');
    panel.setAttribute('aria-hidden', 'false');
    panel.inert = false;
    input.setAttribute('aria-expanded', 'true');
  }

  function close() {
    isOpen = false;
    panel.classList.remove('is-open');
    panel.setAttribute('aria-hidden', 'true');
    panel.inert = true;
    input.setAttribute('aria-expanded', 'false');
    input.removeAttribute('aria-activedescendant');
    rows = [];
    active = -1;
  }

  function setActive(i) {
    if (!rows.length) return;
    active = (i + rows.length) % rows.length;
    rows.forEach((row, n) => {
      const on = n === active;
      row.classList.toggle('bg-surface', on);
      row.setAttribute('aria-selected', String(on));
    });
    input.setAttribute('aria-activedescendant', rows[active].id);
    rows[active].scrollIntoView?.({
      block: 'nearest',
      behavior: reducedMotion() ? 'auto' : 'smooth',
    });
  }

  function group(label, spaced = false) {
    return `<p class="px-2.5 ${spaced ? 'pt-3' : 'pt-1'} pb-1 text-[11.5px] font-medium text-muted">${escapeHtml(
      label,
    )}</p>`;
  }

  function render(query) {
    const { tokens, categories: catHits, apps: appHits, docs: docHits } = runQuery(index, query);
    const shownApps = appHits.slice(0, APP_LIMIT);
    const shownDocs = docHits.slice(0, shownApps.length ? DOC_LIMIT : DOC_LIMIT_ONLY);

    if (!catHits.length && !shownApps.length && !shownDocs.length) {
      body.innerHTML = `<p class="px-3 py-6 text-center text-[13px] text-muted">${escapeHtml(
        fill(strings.searchEmpty, { q: query }),
      )}</p>`;
      openPanel();
      rows = [];
      active = -1;
      return;
    }

    let n = 0;
    let html = '';
    let hasSection = false;

    const renderDocsSection = () => {
      if (!shownDocs.length) return;
      html += group(strings.searchDocs || 'Docs', hasSection);
      hasSection = true;
      html += '<div class="flex flex-col gap-0.5">';
      for (const { doc, snippet } of shownDocs) {
        html += `<a id="sr-${n++}" role="option" aria-selected="false" data-hit href="${escapeHtml(
          docPath(doc.slug),
        )}" class="flex items-center gap-3 rounded-xl px-2.5 py-2 transition-colors duration-140 hover:bg-surface">
          <span class="grid h-8 w-8 shrink-0 place-items-center rounded-lg bg-surface text-muted" aria-hidden="true">
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${ICON_BOOK_TEXT}</svg>
          </span>
          <span class="min-w-0 flex-1">
            <span class="block truncate text-[13.5px] font-medium leading-snug text-ink">${highlight(doc.title, tokens)}</span>
            ${snippet ? `<span class="block truncate text-[12px] leading-snug text-muted">${highlight(snippet, tokens)}</span>` : ''}
          </span>
          ${doc.section ? `<span class="shrink-0 text-[11.5px] text-muted/85">${escapeHtml(doc.section)}</span>` : ''}
        </a>`;
      }
      html += '</div>';
    };

    const renderCategoriesSection = () => {
      if (!catHits.length) return;
      html += group(strings.searchCategories, hasSection);
      hasSection = true;
      html += '<div class="flex flex-col gap-0.5">';
      for (const cat of catHits) {
        html += `<a id="sr-${n++}" role="option" aria-selected="false" data-hit href="${escapeHtml(
          categoryPath(cat.slug),
        )}" class="flex items-center justify-between gap-3 rounded-xl px-2.5 py-2 text-[13.5px] transition-colors duration-140 hover:bg-surface">
          <span class="truncate font-medium text-ink">${highlight(cat.label, tokens)}</span>
          <span class="shrink-0 text-[11.5px] text-muted tabular-nums">${escapeHtml(
            fill(strings.searchCount, { n: cat.n }),
          )}</span>
        </a>`;
      }
      html += '</div>';
    };

    const renderAppsSection = () => {
      if (!shownApps.length) return;
      html += group(strings.searchApps, hasSection);
      hasSection = true;
      html += '<div class="flex flex-col gap-0.5">';
      for (const { app } of shownApps) {
        const icon = app.icon
          ? `<img src="${escapeHtml(app.icon)}" alt="" width="32" height="32"
               class="app-icon h-8 w-8 shrink-0 object-contain" />`
          : `<span class="grid h-8 w-8 shrink-0 place-items-center rounded-lg bg-brand/12 text-xs font-bold text-brand"
               aria-hidden="true">${escapeHtml(app.name.slice(0, 1).toUpperCase())}</span>`;
        html += `<a id="sr-${n++}" role="option" aria-selected="false" data-hit href="${escapeHtml(
          appPath(app.id),
        )}" class="flex items-center gap-3 rounded-xl px-2.5 py-2 transition-colors duration-140 hover:bg-surface">
          ${icon}
          <span class="min-w-0 flex-1">
            <span class="block truncate text-[13.5px] font-medium leading-snug text-ink">${highlight(app.name, tokens)}</span>
            ${summaryLine(app, tokens, 'text-[12px] leading-snug text-muted')}
          </span>
          <span class="shrink-0 text-[11.5px] text-muted/85">${escapeHtml(app.label)}</span>
        </a>`;
      }
      html += '</div>';
      if (appHits.length > shownApps.length) {
        html += `<button type="button" data-search-expand class="mt-1 flex w-full cursor-pointer items-center justify-between gap-2 rounded-xl px-2.5 py-2 text-left text-[12px] font-medium text-brand transition-colors duration-140 hover:bg-surface">
          <span>${escapeHtml(fill(strings.searchMore, { n: appHits.length - shownApps.length }))}</span>
          <span class="shrink-0 font-mono text-[11px] opacity-80" aria-hidden="true">↵</span>
        </button>`;
      }
    };

    if (onDocsPage) {
      renderDocsSection();
      renderCategoriesSection();
      renderAppsSection();
    } else {
      renderCategoriesSection();
      renderAppsSection();
      renderDocsSection();
    }

    body.innerHTML = html;
    openPanel();
    rows = Array.from(body.querySelectorAll('[data-hit]'));
    // Leave rows unselected until arrow keys move: Enter opens the centered
    // virtual-scroll modal by default so every matching app is browsable.
    active = -1;
    input.removeAttribute('aria-activedescendant');
  }

  // ---------- Centered virtual-scroll modal (wenruo SearchModal style) ----------
  const sClear = strings.searchClear || 'Clear search';
  const sClose = strings.searchClose || 'Close search';
  const sSelect = strings.searchHintSelect || 'Select';
  const sHintClose = strings.searchHintClose || 'Close';
  const sOpen = strings.searchHintOpen || 'Open';
  const reducedMotion = () => matchMedia('(prefers-reduced-motion: reduce)').matches;
  const kbdCls =
    'inline-flex h-5 min-w-5 items-center justify-center rounded-md border border-line/80 bg-surface px-1.5 font-sans text-[11px] font-medium leading-none text-muted';

  let mRoot = null;
  let mBackdrop = null;
  let mSheet = null;
  let mInput = null;
  let mCount = null;
  let mClear = null;
  let mEscKbd = null;
  let mFilters = null;
  let mFilterOptions = null;
  let mClearFilters = null;
  let mSort = null;
  let mScroller = null;
  let mSpacer = null;
  let mEmpty = null;
  let mOpen = false;
  let mClosing = false;
  let mItems = []; // [{ kind: 'app'|'doc', app?, doc?, snippet?, href }]
  let mTokens = [];
  let mActive = -1;
  let mActiveSource = null; // 'keyboard' | 'pointer' | null
  let mLastStart = -1;
  let mLastEnd = -1;
  let mRafId = null;
  let mScrollRafId = null;
  let mScrollStartTop = 0;
  let mScrollTargetTop = 0;
  let mScrollStartedAt = 0;
  let mScrollDuration = 150;
  let mAnims = [];
  let mReleaseScroll = null;
  let mResizeObserver = null;
  let mLastMouseX = -1;
  let mLastMouseY = -1;
  const selectedFilters = Object.fromEntries(FILTER_GROUPS.map((group) => [group, new Set()]));
  const filterNumber = new Intl.NumberFormat(meta.lang || undefined);

  const ensureModalControls = () => {
    if (mFilterOptions) return;
    for (const option of mSort.options) option.disabled = !index.sorts[option.value];
    const categories = [...new Set(index.apps.flatMap((app) => app.sections))]
      .map((slug) => [slug, meta.sections[slug] || slug])
      .sort((a, b) => a[1].localeCompare(b[1], meta.lang));
    const options = {
      categories,
      license: [
        ['open-source', strings.searchFilterOpenSource, strings.searchFilterOpenSourceTitle],
        ['source-available', strings.searchFilterSourceAvailable, strings.searchFilterSourceAvailableTitle],
        ['proprietary', strings.searchFilterProprietary, strings.searchFilterProprietaryTitle],
      ],
      arches: [['aarch64', 'aarch64'], ['x86_64', 'x86_64']],
    };
    const labels = {
      categories: strings.searchCategories,
      license: strings.searchFilterLicense,
      arches: strings.searchFilterArches,
    };
    mFilters.querySelector('[data-search-filter-groups]').innerHTML = FILTER_GROUPS.map((group) => `
      <details name="search-filter-group" class="min-w-0 rounded-lg bg-surface">
        <summary data-filter-group="${group}" class="cursor-pointer rounded-lg px-2 py-1.5 font-medium text-ink hover:bg-surface-hover data-[selected=true]:text-brand">${escapeHtml(labels[group])} <span class="tabular-nums"></span></summary>
        <div role="group" aria-label="${escapeHtml(labels[group])}" class="grid max-h-[min(26vh,10rem)] grid-cols-2 overflow-y-auto overscroll-contain px-1 pb-1 sm:grid-cols-1 [@media(max-height:400px)]:max-h-none">
          ${options[group].map(([value, label, title]) => `
            <label${title ? ` title="${escapeHtml(title)}"` : ''} class="flex cursor-pointer items-start gap-1.5 rounded px-1 py-1 text-ink hover:bg-surface-hover">
              <input type="checkbox" name="${group}" value="${escapeHtml(value)}" class="mt-0.5 shrink-0 accent-brand">
              <span class="min-w-0 wrap-break-word">${escapeHtml(label)} <span class="text-muted tabular-nums">(0)</span></span>
            </label>`).join('')}
        </div>
      </details>`).join('');
    mFilterOptions = Array.from(mFilters.querySelectorAll('input'), (checkbox) => ({
      checkbox,
      count: checkbox.nextElementSibling.lastElementChild,
    }));
  };

  const cancelModalAnims = () => {
    for (const a of mAnims) a.cancel();
    mAnims = [];
  };

  const unlockModalScroll = () => {
    mReleaseScroll?.();
    mReleaseScroll = null;
  };

  const syncModalClear = () => {
    if (!mInput) return;
    const has = mInput.value.length > 0;
    if (mClear) mClear.hidden = !has;
    if (mEscKbd) mEscKbd.classList.toggle('!hidden', has);
  };

  const renderModalRow = (item, i) => {
    const on = i === mActive;
    const top = VLIST_PAD_Y + i * VROW_H;
    const cls = `flex items-center gap-3.5 rounded-xl px-3 transition-colors duration-100${
      on ? ' bg-surface' : ''
    }`;
    const style = `position:absolute;top:${top}px;left:8px;right:8px;height:${VROW_H - 4}px`;

    if (item.kind === 'doc') {
      const { doc, snippet } = item;
      return `<a id="sm-${i}" role="option" aria-selected="${on}" data-vidx="${i}" href="${escapeHtml(
        item.href,
      )}" style="${style}" class="${cls}">
        <span class="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-surface text-muted" aria-hidden="true">
          ${svgIcon(ICON_BOOK_TEXT, 16)}
        </span>
        <span class="min-w-0 flex-1">
          <span class="block truncate text-[14px] font-semibold leading-snug text-ink">${highlight(doc.title, mTokens)}</span>
          ${snippet ? `<span class="block truncate text-[12.5px] leading-snug text-muted">${highlight(snippet, mTokens)}</span>` : ''}
        </span>
        ${doc.section ? `<span class="shrink-0 text-[11.5px] text-muted/85">${escapeHtml(doc.section)}</span>` : ''}
      </a>`;
    }

    const { app } = item;
    const icon = app.icon
      ? `<img src="${escapeHtml(app.icon)}" alt="" width="36" height="36" decoding="async"
           class="app-icon h-9 w-9 shrink-0 object-contain" />`
      : `<span class="grid h-9 w-9 shrink-0 place-items-center rounded-xl bg-brand/12 text-xs font-bold text-brand"
           aria-hidden="true">${escapeHtml(app.name.slice(0, 1).toUpperCase())}</span>`;
    return `<a id="sm-${i}" role="option" aria-selected="${on}" data-vidx="${i}" href="${escapeHtml(
      item.href,
    )}" style="${style}" class="${cls}">
      ${icon}
      <span class="min-w-0 flex-1">
        <span class="block truncate text-[14px] font-semibold leading-snug text-ink">${highlight(app.name, mTokens)}</span>
        ${summaryLine(app, mTokens, 'text-[12.5px] leading-snug text-muted')}
      </span>
      <span class="shrink-0 text-[11.5px] text-muted/85">${escapeHtml(app.label)}</span>
    </a>`;
  };

  const paintModalWindow = (force = false) => {
    if (!mScroller || !mSpacer) return;
    if (!mItems.length) {
      mSpacer.style.height = '0px';
      mSpacer.innerHTML = '';
      mLastStart = -1;
      mLastEnd = -1;
      return;
    }
    const viewportH = mScroller.clientHeight || 480;
    const scrollTop = mScroller.scrollTop;
    const start = Math.max(0, Math.floor((scrollTop - VLIST_PAD_Y) / VROW_H) - VOVERSCAN);
    const end = Math.min(mItems.length, Math.ceil((scrollTop - VLIST_PAD_Y + viewportH) / VROW_H) + VOVERSCAN);
    if (!force && start === mLastStart && end === mLastEnd) return;
    mLastStart = start;
    mLastEnd = end;

    const totalH = mItems.length * VROW_H + VLIST_PAD_Y * 2 - 4;
    mSpacer.style.height = `${totalH}px`;
    let html = '';
    for (let i = start; i < end; i++) {
      html += renderModalRow(mItems[i], i);
    }
    mSpacer.innerHTML = html;
  };

  const scheduleModalPaint = () => {
    if (mRafId !== null) return;
    mRafId = requestAnimationFrame(() => {
      mRafId = null;
      paintModalWindow(false);
    });
  };

  const cancelModalScroll = () => {
    if (mScrollRafId !== null) {
      cancelAnimationFrame(mScrollRafId);
      mScrollRafId = null;
    }
  };

  const smoothScrollModalTo = (targetTop) => {
    if (!mScroller) return;
    const viewH = mScroller.clientHeight || 480;
    const maxScroll = Math.max(0, mScroller.scrollHeight - viewH);
    const clamped = Math.max(0, Math.min(maxScroll, targetTop));
    mScrollTargetTop = clamped;

    const startTop = mScroller.scrollTop;
    const dist = Math.abs(clamped - startTop);
    if (dist < 1) {
      cancelModalScroll();
      return;
    }
    if (reducedMotion() || dist > viewH * 2.5) {
      cancelModalScroll();
      mScroller.scrollTop = clamped;
      paintModalWindow(false);
      return;
    }

    mScrollStartTop = startTop;
    mScrollStartedAt = performance.now();
    mScrollDuration = dist <= VROW_H * 2 ? 150 : Math.min(260, 150 + (dist / viewH) * 80);

    if (mScrollRafId !== null) return;
    const step = (now) => {
      mScrollRafId = null;
      if (!mScroller || !mOpen) return;
      const t = Math.min(1, (now - mScrollStartedAt) / mScrollDuration);
      const eased = 1 - Math.pow(1 - t, 3);
      mScroller.scrollTop = mScrollStartTop + (mScrollTargetTop - mScrollStartTop) * eased;
      paintModalWindow(false);
      if (t < 1) {
        mScrollRafId = requestAnimationFrame(step);
      }
    };
    mScrollRafId = requestAnimationFrame(step);
  };

  const ensureModalActiveVisible = () => {
    if (!mScroller || !mItems.length || mActive < 0) return;
    const itemTop = VLIST_PAD_Y + mActive * VROW_H;
    const itemBottom = itemTop + (VROW_H - 4);
    const viewTop = mScrollRafId !== null ? mScrollTargetTop : mScroller.scrollTop;
    const viewH = mScroller.clientHeight || 480;
    const viewBottom = viewTop + viewH;
    const pad = 8;
    if (itemTop - pad < viewTop) {
      smoothScrollModalTo(itemTop - pad);
    } else if (itemBottom + pad > viewBottom) {
      smoothScrollModalTo(itemBottom + pad - viewH);
    }
  };

  const clearModalActive = () => {
    mActive = -1;
    mActiveSource = null;
    mInput?.removeAttribute('aria-activedescendant');
    if (!mSpacer) return;
    for (const row of mSpacer.querySelectorAll('[data-vidx]')) {
      row.setAttribute('aria-selected', 'false');
      row.classList.remove('bg-surface');
    }
  };

  const setModalActive = (nextIdx, { scroll = true, source = 'keyboard' } = {}) => {
    if (!mItems.length) return;
    mActive = (nextIdx + mItems.length) % mItems.length;
    mActiveSource = source;
    mInput?.setAttribute('aria-activedescendant', `sm-${mActive}`);
    if (scroll) ensureModalActiveVisible();
    if (mActive >= mLastStart && mActive < mLastEnd && mSpacer) {
      for (const row of mSpacer.querySelectorAll('[data-vidx]')) {
        const idx = Number(row.dataset.vidx);
        const on = idx === mActive;
        row.setAttribute('aria-selected', String(on));
        row.classList.toggle('bg-surface', on);
      }
    } else {
      paintModalWindow(true);
    }
  };

  const renderModal = (rawQuery) => {
    if (!mRoot || !mScroller || !mSpacer || !mEmpty || !mCount) return;
    const query = rawQuery.trim();
    syncModalClear();

    if (!index) {
      mItems = [];
      mTokens = [];
      mActive = -1;
      mCount.hidden = true;
      mSpacer.innerHTML = '';
      mSpacer.style.height = '0px';
      mEmpty.innerHTML = `<span class="text-[13.5px] text-muted">${escapeHtml(strings.loading || 'Loading…')}</span>`;
      mEmpty.hidden = false;
      mScroller.hidden = true;
      return;
    }

    const { tokens, apps: appHits, docs: docHits } = query
      ? runQuery(index, query)
      : { tokens: [], apps: index.apps.map((app) => ({ app })), docs: [] };
    mTokens = tokens;
    const hasFilters = FILTER_GROUPS.some((group) => selectedFilters[group].size);
    ensureModalControls();
    const { apps, counts } = filterAppHits(appHits, selectedFilters, mSort.value);
    mFilters.hidden = !appHits.length && !hasFilters;
    mClearFilters.hidden = !hasFilters;
    mSort.hidden = !appHits.length;
    for (const summary of mFilters.querySelectorAll('[data-filter-group]')) {
      const n = selectedFilters[summary.dataset.filterGroup].size;
      summary.dataset.selected = String(n > 0);
      summary.lastElementChild.textContent = n
        ? `(${fill(strings.searchFilterSelected, { n: filterNumber.format(n) })})`
        : '';
    }
    for (const { checkbox, count } of mFilterOptions) {
      count.textContent = `(${filterNumber.format(counts[checkbox.name].get(checkbox.value) || 0)})`;
    }

    if (appHits.length) {
      mItems = apps.map(({ app }) => ({ kind: 'app', app, href: appPath(app.id) }));
    } else {
      mItems = docHits.map(({ doc, snippet }) => ({
        kind: 'doc',
        doc,
        snippet,
        href: docPath(doc.slug),
      }));
    }

    if (mItems.length) {
      mCount.textContent =
        mItems[0].kind === 'app'
          ? fill(strings.searchCount, { n: mItems.length })
          : String(mItems.length);
      mCount.hidden = false;
      mEmpty.hidden = true;
      mScroller.hidden = false;
      cancelModalScroll();
      mScroller.scrollTop = 0;
      mActive = 0;
      mActiveSource = 'keyboard';
      mInput?.setAttribute('aria-activedescendant', 'sm-0');
      paintModalWindow(true);
    } else {
      cancelModalScroll();
      mCount.textContent = hasFilters ? fill(strings.searchCount, { n: 0 }) : '';
      mCount.hidden = !hasFilters;
      mActive = -1;
      mActiveSource = null;
      mInput?.removeAttribute('aria-activedescendant');
      mSpacer.innerHTML = '';
      mSpacer.style.height = '0px';
      mScroller.hidden = true;
      mEmpty.innerHTML = `
        <span class="text-[13.5px] text-muted">${escapeHtml(hasFilters ? strings.searchFilterEmpty : fill(strings.searchEmpty, { q: query }))}</span>
        ${hasFilters ? '' : `<button type="button" data-search-modal-reset class="cursor-pointer rounded-full bg-surface px-3.5 py-1.5 text-[12.5px] font-medium text-ink transition-colors hover:bg-surface-hover">
          ${escapeHtml(sClear)}
        </button>`}`;
      mEmpty.hidden = false;
    }
  };

  const navigateFromModal = (href) => {
    if (!href) return;
    closeModal(true);
    const a = document.createElement('a');
    a.href = href;
    a.style.display = 'none';
    document.body.appendChild(a);
    a.click();
    a.remove();
  };

  const closeModal = (immediate = false) => {
    if (!mRoot || (!mOpen && !mClosing)) return;
    if (mRafId !== null) {
      cancelAnimationFrame(mRafId);
      mRafId = null;
    }
    cancelModalScroll();
    cancelModalAnims();
    mOpen = false;

    if (immediate || reducedMotion() || typeof mSheet?.animate !== 'function') {
      mClosing = false;
      mRoot.hidden = true;
      unlockModalScroll();
      return;
    }

    mClosing = true;
    const exitAnim = mSheet.animate(
      [
        { opacity: 1, transform: 'translate3d(0, 0, 0) scale(1)' },
        { opacity: 0, transform: 'translate3d(0, 10px, 0) scale(0.97)' },
      ],
      { duration: 180, easing: MODAL_CLOSE_EASE, fill: 'forwards' },
    );
    mAnims.push(exitAnim);
    if (mBackdrop) {
      mAnims.push(
        mBackdrop.animate([{ opacity: 1 }, { opacity: 0 }], {
          duration: 180,
          easing: MODAL_CLOSE_EASE,
          fill: 'forwards',
        }),
      );
    }
    exitAnim.onfinish = () => {
      mClosing = false;
      if (mRoot) mRoot.hidden = true;
      unlockModalScroll();
      cancelModalAnims();
    };
  };

  const ensureModal = () => {
    if (mRoot) return;
    const el = document.createElement('div');
    el.hidden = true;
    el.tabIndex = -1;
    el.setAttribute('role', 'dialog');
    el.setAttribute('aria-modal', 'true');
    el.setAttribute('aria-label', strings.searchApps || 'Search apps');
    el.setAttribute('data-search-modal', '');
    el.className = 'fixed inset-0 z-50 flex items-center justify-center p-4 outline-none sm:p-6';
    el.innerHTML = `
      <div data-search-modal-backdrop class="fixed inset-0 bg-black/30 backdrop-blur-[4px] dark:bg-black/60" aria-hidden="true"></div>
      <div data-search-modal-sheet class="relative z-10 flex h-[min(620px,calc(100vh-48px))] w-full max-w-[720px] flex-col overflow-hidden rounded-2xl border border-line/80 bg-surface-elevated shadow-[0_0_0_0.5px_rgba(0,0,0,0.06),0_12px_32px_-6px_rgba(0,0,0,0.12),0_28px_64px_-14px_rgba(0,0,0,0.2)] dark:shadow-2xl">
        <div class="flex shrink-0 items-center gap-3 border-b border-line/70 px-5 py-3.5">
          ${svgIcon(ICONS.search, 17, 'shrink-0 text-muted/80')}
          <input
            type="search"
            data-search-modal-input
            autocomplete="off"
            spellcheck="false"
            role="combobox"
            aria-expanded="true"
            aria-controls="search-modal-list"
            aria-autocomplete="list"
            aria-label="${escapeHtml(input.getAttribute('aria-label') || strings.searchApps || 'Search')}"
            placeholder="${escapeHtml(input.getAttribute('placeholder') || '')}"
            class="min-w-0 flex-1 bg-transparent text-[16px] leading-snug text-ink placeholder:text-muted/75 outline-none"
          />
          <span data-search-modal-count hidden aria-live="polite" class="shrink-0 rounded-full bg-surface px-2.5 py-0.5 text-[12px] font-medium text-muted tabular-nums"></span>
          <button
            type="button"
            data-search-modal-clear
            hidden
            aria-label="${escapeHtml(sClear)}"
            class="inline-flex h-7 w-7 shrink-0 cursor-pointer items-center justify-center rounded-lg text-muted transition-colors duration-140 hover:bg-surface hover:text-ink"
          >${svgIcon(ICONS.x, 14, '', 2.1)}</button>
          <kbd data-search-modal-esc aria-hidden="true" class="${kbdCls} hidden sm:inline-flex">Esc</kbd>
          <button
            type="button"
            data-search-modal-close
            aria-label="${escapeHtml(sClose)}"
            class="inline-flex h-7 w-7 shrink-0 cursor-pointer items-center justify-center rounded-lg text-muted transition-colors duration-140 hover:bg-surface hover:text-ink sm:hidden"
          >${svgIcon(ICONS.x, 16, '', 2.1)}</button>
        </div>
        <div data-search-modal-filters hidden class="min-h-0 overflow-y-auto overscroll-contain border-b border-line/70 px-4 py-2 text-[12px] sm:px-5">
          <div data-search-filter-groups class="grid items-start gap-1 sm:grid-cols-3 sm:gap-2"></div>
          <div class="mt-1 flex flex-wrap items-center gap-2">
            <select data-search-modal-sort aria-label="${escapeHtml(strings.searchSortLabel)}" class="max-w-full cursor-pointer rounded-lg bg-surface px-2 py-1.5 font-medium text-ink hover:bg-surface-hover focus-visible:outline-2 focus-visible:outline-brand">
              <option value="relevance">${escapeHtml(strings.searchSortRelevance)}</option>
              <option value="stars">${escapeHtml(strings.searchSortStars)}</option>
              <option value="installs">${escapeHtml(strings.searchSortInstalls)}</option>
            </select>
            <button type="button" data-search-filter-clear hidden class="cursor-pointer rounded px-2 py-1 font-medium text-brand hover:bg-surface">
              ${escapeHtml(strings.searchFilterClear)}
            </button>
          </div>
        </div>
        <div id="search-modal-list" data-search-modal-scroller role="listbox" aria-label="${escapeHtml(strings.searchApps || 'Search results')}" class="relative mr-1 mb-2.5 min-h-[4.5rem] flex-1 overflow-y-auto overscroll-contain sm:mb-0">
          <div data-search-modal-spacer style="position:relative;width:100%;height:0px;"></div>
        </div>
        <div data-search-modal-empty hidden class="flex min-h-[4.5rem] flex-1 flex-col items-center justify-center gap-3 px-6 text-center"></div>
        <footer aria-hidden="true" class="hidden shrink-0 items-center justify-between gap-3 border-t border-line/70 px-5 py-2.5 text-[12px] text-muted sm:flex">
          <div class="flex items-center gap-4">
            <span class="inline-flex items-center gap-1.5">
              <kbd class="${kbdCls}">↑</kbd>
              <kbd class="${kbdCls}">↓</kbd>
              <span>${escapeHtml(sSelect)}</span>
            </span>
            <span class="inline-flex items-center gap-1.5">
              <kbd class="${kbdCls}">Esc</kbd>
              <span>${escapeHtml(sHintClose)}</span>
            </span>
          </div>
          <span class="inline-flex items-center gap-1.5">
            <kbd class="${kbdCls}">↵</kbd>
            <span>${escapeHtml(sOpen)}</span>
          </span>
        </footer>
      </div>`;

    document.body.appendChild(el);
    mRoot = el;
    mBackdrop = el.querySelector('[data-search-modal-backdrop]');
    mSheet = el.querySelector('[data-search-modal-sheet]');
    mInput = el.querySelector('[data-search-modal-input]');
    mCount = el.querySelector('[data-search-modal-count]');
    mClear = el.querySelector('[data-search-modal-clear]');
    mEscKbd = el.querySelector('[data-search-modal-esc]');
    mFilters = el.querySelector('[data-search-modal-filters]');
    mClearFilters = el.querySelector('[data-search-filter-clear]');
    mSort = el.querySelector('[data-search-modal-sort]');
    mScroller = el.querySelector('[data-search-modal-scroller]');
    mSpacer = el.querySelector('[data-search-modal-spacer]');
    mEmpty = el.querySelector('[data-search-modal-empty]');

    el.addEventListener('click', (e) => {
      if (e.target === mRoot || e.target === mBackdrop) closeModal(false);
    });
    el.querySelector('[data-search-modal-close]')?.addEventListener('click', () => closeModal(false));

    mFilters.addEventListener('change', (e) => {
      if (e.target !== mSort) {
        const { name, value, checked } = e.target;
        if (checked) selectedFilters[name].add(value);
        else selectedFilters[name].delete(value);
      }
      renderModal(mInput.value);
    });

    mClearFilters.addEventListener('click', () => {
      clearSearchFilters(selectedFilters, mFilterOptions);
      mInput.focus();
      renderModal(mInput.value);
    });

    mClear?.addEventListener('click', () => {
      if (!mInput) return;
      mInput.value = '';
      input.value = '';
      syncClear();
      renderModal('');
      mInput.focus();
    });

    mEmpty?.addEventListener('click', (e) => {
      if (!(e.target instanceof Element) || !e.target.closest('[data-search-modal-reset]')) return;
      if (!mInput) return;
      mInput.value = '';
      input.value = '';
      syncClear();
      renderModal('');
      mInput.focus();
    });

    mInput?.addEventListener('input', () => {
      input.value = mInput.value;
      syncClear();
      if (!index) {
        renderModal(mInput.value);
        load().then((ok) => {
          if (ok && mOpen && mInput) renderModal(mInput.value);
        });
        return;
      }
      renderModal(mInput.value);
    });

    mScroller?.addEventListener('scroll', scheduleModalPaint, { passive: true });
    mScroller?.addEventListener('wheel', cancelModalScroll, { passive: true });
    mScroller?.addEventListener('touchstart', cancelModalScroll, { passive: true });
    mScroller?.addEventListener('pointerdown', cancelModalScroll, { passive: true });
    mScroller?.addEventListener('mouseleave', () => {
      mLastMouseX = -1;
      mLastMouseY = -1;
      if (mActiveSource === 'pointer') clearModalActive();
    });

    mSpacer?.addEventListener('mousemove', (e) => {
      if (e.clientX === mLastMouseX && e.clientY === mLastMouseY) return;
      mLastMouseX = e.clientX;
      mLastMouseY = e.clientY;
      const link = e.target instanceof Element ? e.target.closest('a[data-vidx]') : null;
      if (!link) return;
      const idx = Number(link.dataset.vidx);
      if (!Number.isFinite(idx)) return;
      if (idx !== mActive) {
        setModalActive(idx, { scroll: false, source: 'pointer' });
      } else {
        mActiveSource = 'pointer';
      }
    });

    mSpacer?.addEventListener('click', (e) => {
      const link = e.target instanceof Element ? e.target.closest('a[data-vidx]') : null;
      if (!link) return;
      // Leave default navigation intact so Astro's ClientRouter handles it cleanly.
      closeModal(true);
    });

    el.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        closeModal(false);
        return;
      }
      if (mFilters.contains(e.target)) return;
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        if (!mItems.length) return;
        e.preventDefault();
        const next = mActive === -1
          ? (e.key === 'ArrowDown' ? 0 : mItems.length - 1)
          : mActive + (e.key === 'ArrowDown' ? 1 : -1);
        setModalActive(next, { source: 'keyboard' });
      } else if (e.key === 'PageDown' || e.key === 'PageUp') {
        if (!mItems.length || !mScroller) return;
        e.preventDefault();
        const step = Math.max(1, Math.floor((mScroller.clientHeight || 480) / VROW_H) - 1);
        const base = mActive === -1 ? 0 : mActive;
        const next = e.key === 'PageDown'
          ? Math.min(mItems.length - 1, base + step)
          : Math.max(0, base - step);
        setModalActive(next, { source: 'keyboard' });
      } else if (e.key === 'Home' || e.key === 'End') {
        if (!mItems.length || e.target === mInput) return;
        e.preventDefault();
        setModalActive(e.key === 'Home' ? 0 : mItems.length - 1, { source: 'keyboard' });
      } else if (e.key === 'Enter' && !(e.target instanceof HTMLButtonElement)) {
        if (mItems.length && mActive >= 0 && mItems[mActive]) {
          e.preventDefault();
          navigateFromModal(mItems[mActive].href);
        }
      }
    });

    if (typeof ResizeObserver === 'function' && mScroller) {
      mResizeObserver = new ResizeObserver(() => {
        if (mOpen) paintModalWindow(true);
      });
      mResizeObserver.observe(mScroller);
    }
  };

  const openModal = (initialQuery) => {
    ensureModal();
    close();
    cancelModalAnims();
    mClosing = false;
    mOpen = true;
    mLastMouseX = -1;
    mLastMouseY = -1;
    if (!mReleaseScroll) mReleaseScroll = acquireScrollLock();

    mInput.value = initialQuery;
    mRoot.hidden = false;
    renderModal(initialQuery);

    if (!index) {
      load().then((ok) => {
        if (ok && mOpen && mInput) renderModal(mInput.value);
      });
    }

    requestAnimationFrame(() => {
      if (!mOpen || !mInput) return;
      mInput.focus({ preventScroll: true });
      try {
        const len = mInput.value.length;
        mInput.setSelectionRange(len, len);
      } catch {}
    });

    if (reducedMotion() || typeof mSheet?.animate !== 'function') return;
    mAnims.push(
      mSheet.animate(
        [
          { opacity: 0, transform: 'translate3d(0, 14px, 0) scale(0.97)' },
          { opacity: 1, transform: 'translate3d(0, 0, 0) scale(1)' },
        ],
        { duration: 250, easing: MODAL_OPEN_EASE },
      ),
    );
    if (mBackdrop) {
      mAnims.push(
        mBackdrop.animate([{ opacity: 0 }, { opacity: 1 }], {
          duration: 220,
          easing: MODAL_OPEN_EASE,
        }),
      );
    }
  };

  signal?.addEventListener('abort', () => {
    closeModal(true);
    mResizeObserver?.disconnect();
    mResizeObserver = null;
    mRoot?.remove();
    mRoot = null;
  }, { once: true });

  function update() {
    syncClear();
    const query = input.value.trim();
    if (!query) return close();
    if (!index) {
      load().then((ok) => {
        if (ok && input.value.trim() === query) render(query);
      });
      return;
    }
    render(query);
  }

  // The full modal with its filters, from whatever is typed so far: empty
  // lists the whole catalog.
  advancedBtn?.addEventListener('click', () => openModal(input.value.trim()), { signal });

  clearBtn?.addEventListener('click', () => {
    input.value = '';
    syncClear();
    close();
    input.focus();
  }, { signal });

  input.addEventListener('input', update, { signal });
  input.addEventListener('focus', () => {
    load();
    syncClear();
    if (input.value.trim()) update();
  }, { signal });

  input.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      if (!isOpen) {
        update();
        return;
      }
      e.preventDefault();
      setActive(
        active === -1
          ? (e.key === 'ArrowDown' ? 0 : rows.length - 1)
          : active + (e.key === 'ArrowDown' ? 1 : -1),
      );
    } else if (e.key === 'Enter') {
      e.preventDefault();
      if (isOpen && active >= 0 && rows[active]) {
        rows[active].click();
        return;
      }
      const query = input.value.trim();
      if (!query) return;
      openModal(query);
    } else if (e.key === 'Escape') {
      if (!isOpen) {
        input.value = '';
        syncClear();
      } else {
        close();
      }
    }
  }, { signal });

  syncClear();

  // Collapse the dropdown immediately when a result link is tapped, or open
  // the full virtual-scroll modal when clicking the "+N more" row.
  body.addEventListener('click', (e) => {
    if (!(e.target instanceof Element)) return;
    if (e.target.closest('[data-search-expand]')) {
      e.preventDefault();
      openModal(input.value.trim());
      return;
    }
    if (e.target.closest('a[data-hit]')) close();
  }, { signal });

  // The panel is anchored to the box, so anything outside dismisses it. Clicks
  // *inside* land on a row, which navigates on its own.
  document.addEventListener('click', (e) => {
    if (!root.contains(e.target)) close();
  }, { signal });

  // The form only exists so the box reads as a search landmark; there is
  // nowhere to submit to, since results are the dropdown.
  input.closest('form')?.addEventListener('submit', (e) => e.preventDefault(), { signal });

  // "/" focuses the box, the way every catalog people already use behaves.
  document.addEventListener('keydown', (e) => {
    if (mOpen) return;
    if (e.key !== '/' || e.ctrlKey || e.metaKey || e.altKey) return;
    const el = document.activeElement;
    if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable)) return;
    e.preventDefault();
    input.focus();
    input.select();
  }, { signal });
}
