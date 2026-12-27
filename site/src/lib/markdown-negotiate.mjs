// Markdown content negotiation and `.md` alias resolution for Cloudflare Pages
// Functions (`functions/index.js` and `functions/_middleware.js`).
//
// Kept in plain JS beside the site's path helpers so the locale table, the docs
// path conventions, and the edge handler share one source of truth and can be
// unit-tested directly under Node.
import { defaultLang, prefixedLocales } from '../i18n/config.mjs';
import { splitDocId } from './docs-paths.mjs';

export const LLMS_LINK_HEADER = '</llms.txt>; rel="alternate"; type="text/plain"';

const MARKDOWN_TYPES = new Set(['text/markdown', 'text/x-markdown']);
const HTML_TYPES = new Set(['text/html', 'application/xhtml+xml']);

/**
 * Whether the client's `Accept` header explicitly asks for Markdown at least as
 * strongly as HTML. Wildcards (`*\/*`, `text\/*`) never opt in, so browsers and
 * default `curl` requests keep receiving HTML.
 */
export function prefersMarkdown(acceptHeader) {
  let mdQ = 0;
  let htmlQ = 0;

  for (const part of String(acceptHeader || '').split(',')) {
    const [rawType, ...params] = part.trim().split(';');
    const type = rawType.trim().toLowerCase();
    if (!type) continue;

    let q = 1;
    for (const p of params) {
      const [k, v] = p.split('=');
      if (k && k.trim().toLowerCase() === 'q' && v !== undefined) {
        const parsed = Number.parseFloat(v.trim());
        q = Number.isFinite(parsed) && parsed >= 0 && parsed <= 1 ? parsed : 0;
        break;
      }
    }

    if (MARKDOWN_TYPES.has(type) && q > mdQ) mdQ = q;
    else if (HTML_TYPES.has(type) && q > htmlQ) htmlQ = q;
  }

  return mdQ > 0 && mdQ >= htmlQ;
}

/** Append a token to a comma-separated `Vary` header without duplicating it. */
export function appendVary(headers, token) {
  const existing = (headers.get('Vary') || '')
    .split(',')
    .map((v) => v.trim())
    .filter(Boolean);
  if (!existing.some((v) => v.toLowerCase() === token.toLowerCase())) {
    existing.push(token);
  }
  headers.set('Vary', existing.join(', '));
}

function dedupe(items) {
  return [...new Set(items)];
}

/**
 * Inspect a request pathname under `/docs` or `/<locale>/docs` (including
 * `/docs.md` and `/<locale>/docs.md`).
 *
 * Returns `null` for non-docs paths, unsafe segments, or non-Markdown file
 * extensions. Otherwise returns:
 * - `kind`: `'page'` (HTML doc URL eligible for `Accept: text/markdown`) or
 *   `'md-alias'` (`.md` URL that may need a redirect to its canonical file under
 *   `/docs/`, e.g. `/docs.md` -> `/docs/README.md` or
 *   `/zh-Hans/docs/users/setup.md` -> `/docs/users/setup.zh-Hans.md`).
 * - `lang`: locale prefix from the URL (`defaultLang` when unprefixed).
 * - `directStatic`: true when `pathname` itself may already exist as a static
 *   `.md` asset (so the Function should try `next()` first).
 * - `candidates`: ordered list of canonical `/docs/.../*.md` paths to probe.
 * - `redirectStatus`: `301` for stable English directory aliases, `302` for
 *   locale aliases (where a translation may be added later).
 */
export function resolveDocsMarkdown(pathname) {
  const raw = String(pathname || '');
  if (!raw.startsWith('/') || raw.includes('\\')) return null;

  let decoded;
  try {
    decoded = decodeURIComponent(raw);
  } catch {
    return null;
  }
  const segments = decoded.split('/');
  if (segments.some((s) => s === '..' || s === '.')) return null;

  let lang = defaultLang;
  let rest = raw;
  for (const loc of prefixedLocales) {
    const prefix = `/${loc}`;
    if (rest === `${prefix}/docs` || rest === `${prefix}/docs.md` || rest.startsWith(`${prefix}/docs/`)) {
      lang = loc;
      rest = rest.slice(prefix.length);
      break;
    }
  }

  // `/docs.md` or `/<locale>/docs.md` -> library index README.
  if (rest === '/docs.md') {
    const candidates =
      lang !== defaultLang ? [`/docs/README.${lang}.md`, '/docs/README.md'] : ['/docs/README.md'];
    return {
      kind: 'md-alias',
      lang,
      directStatic: false,
      candidates,
      redirectStatus: lang !== defaultLang ? 302 : 301,
    };
  }

  if (rest !== '/docs' && !rest.startsWith('/docs/')) return null;

  // Explicit `.md` request under `/docs/` or `/<locale>/docs/`.
  if (rest.endsWith('.md')) {
    const inner = rest.slice('/docs/'.length, -'.md'.length).replace(/^\/+/, '');
    if (!inner || inner.endsWith('/')) return null;

    if (lang === defaultLang) {
      const { base, lang: suffixLang } = splitDocId(inner);
      const isReadme = base === 'README' || base.endsWith('/README');
      const candidates = isReadme
        ? []
        : suffixLang !== defaultLang
          ? [`/docs/${base}/README.${suffixLang}.md`, `/docs/${base}/README.md`]
          : [`/docs/${base}/README.md`];
      return {
        kind: 'md-alias',
        lang: suffixLang,
        directStatic: true,
        candidates,
        redirectStatus: suffixLang !== defaultLang ? 302 : 301,
      };
    }

    // Localized `.md` URL such as `/zh-Hans/docs/users/setup.md` or `/zh-Hans/docs/users.md`.
    const { base } = splitDocId(inner);
    const isReadme = base === 'README' || base.endsWith('/README');
    const candidates = isReadme
      ? [`/docs/${base}.${lang}.md`, `/docs/${base}.md`]
      : [
          `/docs/${base}.${lang}.md`,
          `/docs/${base}.md`,
          `/docs/${base}/README.${lang}.md`,
          `/docs/${base}/README.md`,
        ];
    return {
      kind: 'md-alias',
      lang,
      directStatic: false,
      candidates: dedupe(candidates),
      redirectStatus: 302,
    };
  }

  // Leave other file extensions (e.g. `.json`, `.xml`, `.png`) to static serving.
  const slug = rest.slice('/docs'.length).replace(/^\/+|\/+$/g, '');
  const lastSegment = slug.split('/').pop() || '';
  if (lastSegment.includes('.')) return null;

  if (!slug) {
    const candidates =
      lang !== defaultLang ? [`/docs/README.${lang}.md`, '/docs/README.md'] : ['/docs/README.md'];
    return {
      kind: 'page',
      lang,
      directStatic: false,
      candidates,
      redirectStatus: 301,
    };
  }

  const candidates =
    lang !== defaultLang
      ? [
          `/docs/${slug}.${lang}.md`,
          `/docs/${slug}.md`,
          `/docs/${slug}/README.${lang}.md`,
          `/docs/${slug}/README.md`,
        ]
      : [`/docs/${slug}.md`, `/docs/${slug}/README.md`];

  return {
    kind: 'page',
    lang,
    directStatic: false,
    candidates: dedupe(candidates),
    redirectStatus: 301,
  };
}
