#!/usr/bin/env bash
# Markdown content negotiation, `.md` alias redirects, and Cloudflare Pages
# Function behaviour (`functions/index.js` and `functions/_middleware.js`).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib/assert.sh"
command -v node >/dev/null 2>&1 || { echo "test_markdown_negotiate: SKIP (no node)"; exit 0; }

ROOT="$ROOT" node --input-type=module <<'EOF'
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';

const root = process.env.ROOT;
const importFrom = (rel) => import(pathToFileURL(`${root}/${rel}`).href);

const { prefersMarkdown, resolveDocsMarkdown } = await importFrom('site/src/lib/markdown-negotiate.mjs');
const { onRequest: rootOnRequest } = await importFrom('functions/index.js');
const { onRequest: docsMiddleware } = await importFrom('functions/_middleware.js');

// --- prefersMarkdown --------------------------------------------------------
assert.equal(prefersMarkdown(''), false);
assert.equal(prefersMarkdown(undefined), false);
assert.equal(prefersMarkdown('*/*'), false);
assert.equal(prefersMarkdown('text/*'), false);
assert.equal(prefersMarkdown('text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'), false);
assert.equal(prefersMarkdown('text/markdown'), true);
assert.equal(prefersMarkdown('text/x-markdown'), true);
assert.equal(prefersMarkdown('text/markdown, text/html;q=0.9'), true);
assert.equal(prefersMarkdown('text/markdown; charset=utf-8; q=0.9, text/html; q=0.5'), true);
assert.equal(prefersMarkdown('text/markdown, text/html'), true);
assert.equal(prefersMarkdown('text/html, text/markdown;q=0.5'), false);
assert.equal(prefersMarkdown('text/markdown;q=0'), false);

// --- resolveDocsMarkdown ----------------------------------------------------
assert.equal(resolveDocsMarkdown('/'), null);
assert.equal(resolveDocsMarkdown('/apps/org.example.App/'), null);
assert.equal(resolveDocsMarkdown('/docs-index.json'), null);
assert.equal(resolveDocsMarkdown('/docs/../secret'), null);
assert.equal(resolveDocsMarkdown('/docs/%2e%2e/secret'), null);
assert.equal(resolveDocsMarkdown('/docs/image.png'), null);

assert.deepEqual(resolveDocsMarkdown('/docs.md'), {
  kind: 'md-alias',
  lang: 'en',
  directStatic: false,
  candidates: ['/docs/README.md'],
  redirectStatus: 301,
});
assert.deepEqual(resolveDocsMarkdown('/zh-Hans/docs.md'), {
  kind: 'md-alias',
  lang: 'zh-Hans',
  directStatic: false,
  candidates: ['/docs/README.zh-Hans.md', '/docs/README.md'],
  redirectStatus: 302,
});
assert.deepEqual(resolveDocsMarkdown('/docs/users.md'), {
  kind: 'md-alias',
  lang: 'en',
  directStatic: true,
  candidates: ['/docs/users/README.md'],
  redirectStatus: 301,
});
assert.deepEqual(resolveDocsMarkdown('/zh-Hans/docs/users/override.md'), {
  kind: 'md-alias',
  lang: 'zh-Hans',
  directStatic: false,
  candidates: [
    '/docs/users/override.zh-Hans.md',
    '/docs/users/override.md',
    '/docs/users/override/README.zh-Hans.md',
    '/docs/users/override/README.md',
  ],
  redirectStatus: 302,
});
assert.deepEqual(resolveDocsMarkdown('/docs/users/override/'), {
  kind: 'page',
  lang: 'en',
  directStatic: false,
  candidates: ['/docs/users/override.md', '/docs/users/override/README.md'],
  redirectStatus: 301,
});
assert.deepEqual(resolveDocsMarkdown('/zh-Hans/docs/'), {
  kind: 'page',
  lang: 'zh-Hans',
  directStatic: false,
  candidates: ['/docs/README.zh-Hans.md', '/docs/README.md'],
  redirectStatus: 301,
});

// --- End-to-end mock Cloudflare Pages Functions -----------------------------
const staticFiles = new Map([
  ['/llms.txt', { body: '# FlatPark\n', type: 'text/plain; charset=utf-8' }],
  ['/docs/README.md', { body: '# Docs EN\n', type: 'text/markdown; charset=utf-8' }],
  ['/docs/README.zh-Hans.md', { body: '# 文档 ZH\n', type: 'text/markdown; charset=utf-8' }],
  ['/docs/users/README.md', { body: '# Users EN\n', type: 'text/markdown; charset=utf-8' }],
  ['/docs/users/override.md', { body: '# Override EN\n', type: 'text/markdown; charset=utf-8' }],
  ['/docs/users/override.zh-Hans.md', { body: '# 覆盖 ZH\n', type: 'text/markdown; charset=utf-8' }],
  ['/docs/packagers/playbook.md', { body: '# Playbook EN\n', type: 'text/markdown; charset=utf-8' }],
]);

const env = {
  ASSETS: {
    async fetch(req) {
      const u = new URL(req.url);
      const hit = staticFiles.get(u.pathname);
      if (!hit) return new Response('not found', { status: 404, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
      return new Response(req.method === 'HEAD' ? null : hit.body, {
        status: 200,
        headers: { 'Content-Type': hit.type },
      });
    },
  },
};

function makeNext(request) {
  return async () => {
    const u = new URL(request.url);
    if (staticFiles.has(u.pathname)) return env.ASSETS.fetch(request);
    if (u.pathname === '/' || u.pathname.startsWith('/docs/') || u.pathname.startsWith('/zh-Hans/docs/')) {
      if (u.pathname.includes('missing') || u.pathname.endsWith('.md')) {
        return new Response('404', { status: 404, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
      }
      return new Response('<html>ok</html>', { status: 200, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
    }
    return new Response('404', { status: 404, headers: { 'Content-Type': 'text/html; charset=utf-8' } });
  };
}

// 1. Root `/` with Accept: text/markdown -> /llms.txt as text/markdown (even with zh-CN)
{
  const req = new Request('https://flatpark.org/', {
    headers: { Accept: 'text/markdown', 'Accept-Language': 'zh-CN' },
  });
  const res = await rootOnRequest({ request: req, env, next: makeNext(req) });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'text/markdown; charset=utf-8');
  assert.equal(res.headers.get('content-location'), '/llms.txt');
  assert.match(res.headers.get('vary') || '', /Accept/);
  assert.equal(await res.text(), '# FlatPark\n');
}

// 2. Root `/` with browser Accept -> normal HTML + Vary includes Accept + Link to llms.txt
{
  const req = new Request('https://flatpark.org/', {
    headers: { Accept: 'text/html,application/xhtml+xml,*/*;q=0.8' },
  });
  const res = await rootOnRequest({ request: req, env, next: makeNext(req) });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'text/html; charset=utf-8');
  assert.match(res.headers.get('vary') || '', /Accept/);
  assert.match(res.headers.get('link') || '', /<\/llms\.txt>; rel="alternate"/);
}

// 3. Docs HTML page with Accept: text/markdown -> returns Markdown directly
{
  const req = new Request('https://flatpark.org/docs/users/override/', {
    headers: { Accept: 'text/markdown, text/html;q=0.9' },
  });
  const res = await docsMiddleware({ request: req, env, next: makeNext(req) });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'text/markdown; charset=utf-8');
  assert.equal(res.headers.get('content-location'), '/docs/users/override.md');
  assert.match(res.headers.get('vary') || '', /Accept/);
  assert.equal(await res.text(), '# Override EN\n');
}

// 4. Localized docs page with Accept: text/markdown -> translated file, or English fallback
{
  const reqZh = new Request('https://flatpark.org/zh-Hans/docs/users/override/', {
    headers: { Accept: 'text/markdown' },
  });
  const resZh = await docsMiddleware({ request: reqZh, env, next: makeNext(reqZh) });
  assert.equal(resZh.status, 200);
  assert.equal(resZh.headers.get('content-location'), '/docs/users/override.zh-Hans.md');
  assert.equal(await resZh.text(), '# 覆盖 ZH\n');

  const reqFallback = new Request('https://flatpark.org/zh-Hans/docs/packagers/playbook/', {
    headers: { Accept: 'text/markdown' },
  });
  const resFallback = await docsMiddleware({ request: reqFallback, env, next: makeNext(reqFallback) });
  assert.equal(resFallback.status, 200);
  assert.equal(resFallback.headers.get('content-location'), '/docs/packagers/playbook.md');
  assert.equal(await resFallback.text(), '# Playbook EN\n');
}

// 5. Docs HTML page with normal Accept -> HTML + Vary: Accept + Link header
{
  const req = new Request('https://flatpark.org/docs/users/override/', {
    headers: { Accept: 'text/html,*/*;q=0.8' },
  });
  const res = await docsMiddleware({ request: req, env, next: makeNext(req) });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('content-type'), 'text/html; charset=utf-8');
  assert.equal(res.headers.get('vary'), 'Accept');
  assert.match(res.headers.get('link') || '', /<\/llms\.txt>; rel="alternate"/);
}

// 6. Directory `.md` aliases redirect to canonical README.md
{
  const reqRoot = new Request('https://flatpark.org/docs.md');
  const resRoot = await docsMiddleware({ request: reqRoot, env, next: makeNext(reqRoot) });
  assert.equal(resRoot.status, 301);
  assert.equal(resRoot.headers.get('location'), 'https://flatpark.org/docs/README.md');

  const reqSec = new Request('https://flatpark.org/docs/users.md');
  const resSec = await docsMiddleware({ request: reqSec, env, next: makeNext(reqSec) });
  assert.equal(resSec.status, 301);
  assert.equal(resSec.headers.get('location'), 'https://flatpark.org/docs/users/README.md');

  const reqDirect = new Request('https://flatpark.org/docs/users/override.md');
  const resDirect = await docsMiddleware({ request: reqDirect, env, next: makeNext(reqDirect) });
  assert.equal(resDirect.status, 200);
  assert.equal(await resDirect.text(), '# Override EN\n');
}

// 7. Localized `.md` aliases redirect to canonical `/docs/...` file (302)
{
  const reqZhRoot = new Request('https://flatpark.org/zh-Hans/docs.md');
  const resZhRoot = await docsMiddleware({ request: reqZhRoot, env, next: makeNext(reqZhRoot) });
  assert.equal(resZhRoot.status, 302);
  assert.equal(resZhRoot.headers.get('location'), 'https://flatpark.org/docs/README.zh-Hans.md');

  const reqZhPage = new Request('https://flatpark.org/zh-Hans/docs/users/override.md');
  const resZhPage = await docsMiddleware({ request: reqZhPage, env, next: makeNext(reqZhPage) });
  assert.equal(resZhPage.status, 302);
  assert.equal(resZhPage.headers.get('location'), 'https://flatpark.org/docs/users/override.zh-Hans.md');

  const reqZhFallback = new Request('https://flatpark.org/zh-Hans/docs/packagers/playbook.md');
  const resZhFallback = await docsMiddleware({ request: reqZhFallback, env, next: makeNext(reqZhFallback) });
  assert.equal(resZhFallback.status, 302);
  assert.equal(resZhFallback.headers.get('location'), 'https://flatpark.org/docs/packagers/playbook.md');
}

// 8. Missing page with Accept: text/markdown falls through to 404
{
  const req = new Request('https://flatpark.org/docs/missing/', {
    headers: { Accept: 'text/markdown' },
  });
  const res = await docsMiddleware({ request: req, env, next: makeNext(req) });
  assert.equal(res.status, 404);
}
EOF

echo "test_markdown_negotiate: ok"
