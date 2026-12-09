// Pure route classifier & lightweight first-screen skeleton markup generator.
// Shared by Base.astro (SSR first-byte boot skeleton) and nav-skeleton.js
// (runtime ClientRouter navigation skeleton) so both stay 100% in sync.
import { defaultLang, locales } from '../i18n/config.mjs';

const PREFIXED = locales.filter((l) => l !== defaultLang);
const LOCALE_RE = PREFIXED.length
  ? new RegExp(`^/(?:${PREFIXED.map((l) => l.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|')})(?=/|$)`)
  : null;

export function classifyRoute(pathname) {
  const raw = pathname || '/';
  const stripped = (LOCALE_RE ? raw.replace(LOCALE_RE, '') : raw) || '/';
  const p = stripped.endsWith('/') ? stripped : `${stripped}/`;
  if (p === '/') return 'home';
  if (p === '/apps/') return 'apps';
  if (p.startsWith('/apps/')) return 'app-detail';
  if (p === '/collections/') return 'collections';
  if (p.startsWith('/collections/')) return 'collection-detail';
  if (p.startsWith('/docs/')) return 'docs';
  return 'generic';
}

export function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

const APP_CARD_SKEL = `<div class="nav-skel-card flex min-h-[6rem] items-center gap-3.5 rounded-2xl p-4"><div class="nav-skel-block-strong h-14 w-14 shrink-0 rounded-xl"></div><div class="min-w-0 flex-1 space-y-2"><div class="nav-skel-block-strong h-4 w-3/5 rounded-md"></div><div class="nav-skel-block-strong h-3 w-11/12 rounded-md"></div><div class="nav-skel-block-strong h-3 w-2/3 rounded-md"></div></div></div>`;

const BOARD_ROW_SKEL = `<div class="flex items-center gap-3 py-2"><div class="nav-skel-block-strong h-11 w-11 shrink-0 rounded-xl"></div><div class="min-w-0 flex-1 space-y-2"><div class="nav-skel-block-strong h-3.5 w-2/5 rounded-md"></div><div class="nav-skel-block-strong h-3 w-4/5 rounded-md"></div></div></div>`;

const ICON_TILE_SKEL = `<div class="nav-skel-block-strong h-12 w-12 rounded-xl"></div>`;

export function buildSkeletonMarkup(kind) {
  switch (kind) {
    case 'home':
      return `<div class="mx-auto max-w-7xl px-5 pt-6 pb-8">
        <div class="nav-skel-block h-9 w-36 rounded-xl"></div>
        <div class="mt-4 grid gap-4 lg:grid-cols-12">
          <div class="nav-skel-block h-[240px] rounded-2xl sm:h-[268px] lg:col-span-7"></div>
          <div class="flex flex-col gap-4 lg:col-span-5">
            <div class="nav-skel-block h-36 rounded-2xl"></div>
            <div class="grid grid-cols-2 gap-4">
              <div class="nav-skel-block h-28 rounded-2xl"></div>
              <div class="nav-skel-block h-28 rounded-2xl"></div>
            </div>
          </div>
        </div>
        <div class="mt-4 grid gap-4 lg:grid-cols-2">
          <div class="nav-skel-card rounded-2xl p-5">
            <div class="nav-skel-block-strong h-5 w-32 rounded-md"></div>
            <div class="mt-3 grid grid-cols-1 gap-x-6 sm:grid-cols-2">${BOARD_ROW_SKEL.repeat(4)}</div>
          </div>
          <div class="nav-skel-card rounded-2xl p-5">
            <div class="nav-skel-block-strong h-5 w-32 rounded-md"></div>
            <div class="mt-3 grid grid-cols-1 gap-x-6 sm:grid-cols-2">${BOARD_ROW_SKEL.repeat(4)}</div>
          </div>
        </div>
      </div>`;

    case 'apps':
      return `<div class="mx-auto max-w-6xl px-5 py-8">
        <div class="grid gap-8 lg:grid-cols-[220px_1fr]">
          <div class="hidden flex-col gap-2 lg:flex">
            <div class="nav-skel-block-strong mb-1 h-4 w-24 rounded-md"></div>
            <div class="nav-skel-block h-8 w-full rounded-lg"></div>
            <div class="nav-skel-block h-8 w-11/12 rounded-lg"></div>
            <div class="nav-skel-block h-8 w-4/5 rounded-lg"></div>
            <div class="nav-skel-block h-8 w-10/12 rounded-lg"></div>
            <div class="nav-skel-block h-8 w-3/4 rounded-lg"></div>
            <div class="nav-skel-block h-8 w-5/6 rounded-lg"></div>
            <div class="nav-skel-block h-8 w-4/5 rounded-lg"></div>
          </div>
          <div>
            <div class="flex items-center justify-between gap-4">
              <div class="nav-skel-block h-8 w-40 rounded-xl"></div>
              <div class="nav-skel-block h-9 w-36 rounded-xl"></div>
            </div>
            <div class="mt-6 grid grid-cols-[repeat(auto-fill,minmax(280px,1fr))] gap-4">${APP_CARD_SKEL.repeat(9)}</div>
          </div>
        </div>
      </div>`;

    case 'app-detail':
      return `<div class="mx-auto max-w-7xl px-5 pt-6 pb-10">
        <div class="nav-skel-block h-4 w-28 rounded-md"></div>
        <div class="mt-6 grid items-center gap-8 border-b border-line/70 pb-9 md:grid-cols-[minmax(0,1fr)_220px] lg:grid-cols-[minmax(0,1fr)_340px] lg:gap-12">
          <div class="min-w-0 space-y-4">
            <div class="nav-skel-block h-12 w-72 max-w-[75vw] rounded-xl"></div>
            <div class="nav-skel-block h-4 w-36 rounded-md"></div>
            <div class="flex items-center gap-6 pt-2">
              <div class="space-y-1.5"><div class="nav-skel-block h-4 w-16 rounded-md"></div><div class="nav-skel-block h-3 w-20 rounded-md"></div></div>
              <div class="space-y-1.5"><div class="nav-skel-block h-4 w-16 rounded-md"></div><div class="nav-skel-block h-3 w-20 rounded-md"></div></div>
              <div class="space-y-1.5"><div class="nav-skel-block h-4 w-16 rounded-md"></div><div class="nav-skel-block h-3 w-16 rounded-md"></div></div>
            </div>
            <div class="flex items-center gap-4 pt-2">
              <div class="nav-skel-block h-11 w-44 rounded-xl"></div>
              <div class="nav-skel-block h-5 w-28 rounded-md"></div>
            </div>
          </div>
          <div class="hidden items-center justify-center md:flex">
            <div class="nav-skel-block h-44 w-44 rounded-[24%] lg:h-52 lg:w-52"></div>
          </div>
        </div>
        <div class="mt-9 grid items-start gap-10 lg:grid-cols-[minmax(0,1fr)_340px] lg:gap-12">
          <div class="space-y-6">
            <div class="nav-skel-block aspect-[16/10] max-h-[26rem] w-full rounded-2xl"></div>
            <div class="space-y-2.5 pt-2">
              <div class="nav-skel-block h-6 w-32 rounded-lg"></div>
              <div class="nav-skel-block h-4 w-full rounded-md"></div>
              <div class="nav-skel-block h-4 w-11/12 rounded-md"></div>
              <div class="nav-skel-block h-4 w-4/5 rounded-md"></div>
            </div>
          </div>
          <div class="space-y-6">
            <div class="nav-skel-card space-y-3 rounded-2xl p-5">
              <div class="nav-skel-block-strong h-4 w-24 rounded-md"></div>
              <div class="nav-skel-block-strong h-4 w-full rounded-md"></div>
              <div class="nav-skel-block-strong h-4 w-5/6 rounded-md"></div>
              <div class="nav-skel-block-strong h-4 w-3/4 rounded-md"></div>
            </div>
            <div class="space-y-2">
              <div class="nav-skel-block h-5 w-28 rounded-md"></div>
              ${BOARD_ROW_SKEL.repeat(4)}
            </div>
          </div>
        </div>
      </div>`;

    case 'collections':
      return `<div>
        <div class="flex h-[230px] items-end border-b border-line/70 bg-surface sm:h-[270px]">
          <div class="mx-auto flex w-full max-w-7xl items-end justify-between px-5 pb-8">
            <div class="space-y-3">
              <div class="nav-skel-block-strong h-10 w-52 rounded-xl"></div>
              <div class="nav-skel-block-strong h-4 w-80 max-w-[75vw] rounded-md"></div>
            </div>
            <div class="hidden gap-6 md:flex">
              <div class="nav-skel-block-strong h-10 w-16 rounded-lg"></div>
              <div class="nav-skel-block-strong h-10 w-16 rounded-lg"></div>
            </div>
          </div>
        </div>
        <div class="mx-auto max-w-7xl px-5 py-8">
          <div class="grid grid-cols-1 gap-4 md:grid-cols-2">
            <div class="nav-skel-card flex flex-col justify-between gap-6 rounded-2xl p-6 md:col-span-2 md:flex-row md:items-center">
              <div class="space-y-2.5 md:max-w-md md:flex-1">
                <div class="nav-skel-block-strong h-4 w-20 rounded-md"></div>
                <div class="nav-skel-block-strong h-7 w-48 rounded-lg"></div>
                <div class="nav-skel-block-strong h-4 w-full rounded-md"></div>
              </div>
              <div class="grid w-fit grid-cols-5 gap-3">${ICON_TILE_SKEL.repeat(5)}</div>
            </div>
            <div class="nav-skel-card space-y-5 rounded-2xl p-6">
              <div class="grid w-fit grid-cols-5 gap-3">${ICON_TILE_SKEL.repeat(5)}</div>
              <div class="space-y-2">
                <div class="nav-skel-block-strong h-6 w-40 rounded-lg"></div>
                <div class="nav-skel-block-strong h-4 w-11/12 rounded-md"></div>
              </div>
            </div>
            <div class="nav-skel-card space-y-5 rounded-2xl p-6">
              <div class="grid w-fit grid-cols-5 gap-3">${ICON_TILE_SKEL.repeat(5)}</div>
              <div class="space-y-2">
                <div class="nav-skel-block-strong h-6 w-40 rounded-lg"></div>
                <div class="nav-skel-block-strong h-4 w-11/12 rounded-md"></div>
              </div>
            </div>
          </div>
        </div>
      </div>`;

    case 'collection-detail':
      return `<div class="mx-auto max-w-6xl px-5 pt-6 pb-10">
        <div class="nav-skel-block h-4 w-36 rounded-md"></div>
        <div class="mt-4 space-y-3">
          <div class="nav-skel-block h-9 w-56 rounded-xl"></div>
          <div class="nav-skel-block h-4 w-96 max-w-[85vw] rounded-md"></div>
          <div class="nav-skel-block h-4 w-72 max-w-[70vw] rounded-md"></div>
        </div>
        <div class="mt-8 grid grid-cols-[repeat(auto-fill,minmax(320px,1fr))] gap-4">${APP_CARD_SKEL.repeat(6)}</div>
      </div>`;

    case 'docs':
      return `<div class="border-t border-line/70">
        <div class="mx-auto grid max-w-7xl grid-cols-1 px-5 lg:grid-cols-[248px_minmax(0,1fr)] xl:grid-cols-[248px_minmax(0,1fr)_224px]">
          <div class="hidden flex-col gap-2.5 border-r border-line/70 py-8 pr-5 lg:flex">
            <div class="nav-skel-block-strong h-7 w-32 rounded-lg"></div>
            <div class="nav-skel-block-strong mt-4 h-4 w-24 rounded-md"></div>
            <div class="nav-skel-block h-6 w-11/12 rounded-md"></div>
            <div class="nav-skel-block h-6 w-5/6 rounded-md"></div>
            <div class="nav-skel-block h-6 w-10/12 rounded-md"></div>
            <div class="nav-skel-block-strong mt-4 h-4 w-28 rounded-md"></div>
            <div class="nav-skel-block h-6 w-10/12 rounded-md"></div>
            <div class="nav-skel-block h-6 w-3/4 rounded-md"></div>
            <div class="nav-skel-block h-6 w-5/6 rounded-md"></div>
          </div>
          <div class="min-w-0 py-8 lg:px-10 xl:px-12">
            <div class="mx-auto max-w-[46rem] space-y-4">
              <div class="nav-skel-block h-3.5 w-32 rounded-md"></div>
              <div class="nav-skel-block h-10 w-2/3 rounded-xl"></div>
              <div class="space-y-2.5 pt-2">
                <div class="nav-skel-block h-4 w-full rounded-md"></div>
                <div class="nav-skel-block h-4 w-11/12 rounded-md"></div>
                <div class="nav-skel-block h-4 w-4/5 rounded-md"></div>
              </div>
              <div class="nav-skel-block mt-8 h-6 w-1/3 rounded-lg"></div>
              <div class="nav-skel-block h-28 w-full rounded-xl"></div>
              <div class="space-y-2.5 pt-1">
                <div class="nav-skel-block h-4 w-full rounded-md"></div>
                <div class="nav-skel-block h-4 w-5/6 rounded-md"></div>
              </div>
            </div>
          </div>
          <div class="hidden flex-col gap-2 py-8 pl-4 xl:flex">
            <div class="nav-skel-block-strong h-4 w-24 rounded-md"></div>
            <div class="nav-skel-block mt-2 h-4 w-4/5 rounded-md"></div>
            <div class="nav-skel-block h-4 w-3/4 rounded-md"></div>
            <div class="nav-skel-block h-4 w-5/6 rounded-md"></div>
            <div class="nav-skel-block h-4 w-2/3 rounded-md"></div>
          </div>
        </div>
      </div>`;

    default:
      return `<div class="mx-auto max-w-5xl px-5 py-10 space-y-4">
        <div class="nav-skel-block h-8 w-56 rounded-xl"></div>
        <div class="nav-skel-block h-4 w-full rounded-md"></div>
        <div class="nav-skel-block h-4 w-11/12 rounded-md"></div>
        <div class="nav-skel-block h-4 w-4/5 rounded-md"></div>
        <div class="nav-skel-block mt-4 h-40 w-full rounded-2xl"></div>
      </div>`;
  }
}
