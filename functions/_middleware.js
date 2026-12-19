// Cloudflare Pages middleware for docs Markdown negotiation and `.md` aliases.
//
// `site/public/_routes.json` scopes invocations to `/` and docs paths only, so
// `/apps/*`, `/_astro/*`, `/icons/*` and other static assets never pay a
// Function invocation.
//
// Behaviour on docs routes:
// 1. HTML doc pages (`/docs/...`, `/<locale>/docs/...`):
//    - If the client sends `Accept: text/markdown`, serve the corresponding
//      static `.md` file from `env.ASSETS` with `Vary: Accept` and
//      `Content-Location`.
//    - Otherwise serve the static HTML with `Vary: Accept` and an RFC 8288
//      `Link` header pointing to `/llms.txt`.
// 2. `.md` alias URLs (`/docs.md`, `/docs/users.md`, `/<locale>/docs/*.md`):
//    - Redirect to the canonical `.md` file under `/docs/` (e.g.
//      `/docs/README.md` or `/docs/users/setup.zh-Hans.md`) so relative `.md`
//      links inside the document continue to resolve against the real path.
import {
  LLMS_LINK_HEADER,
  appendVary,
  prefersMarkdown,
  resolveDocsMarkdown,
} from '../site/src/lib/markdown-negotiate.mjs';

function isMarkdownResponse(res) {
  return res.status === 200 && (res.headers.get('content-type') || '').toLowerCase().includes('text/markdown');
}

async function findMarkdownAsset(env, baseUrl, candidates, method) {
  if (!env?.ASSETS || !candidates.length) return null;
  for (const path of candidates) {
    const assetUrl = new URL(path, baseUrl);
    const res = await env.ASSETS.fetch(new Request(assetUrl, { method }));
    if (isMarkdownResponse(res)) {
      return { path, response: res };
    }
    await res.body?.cancel?.();
  }
  return null;
}

function redirectTo(baseUrl, targetPath, status) {
  return new Response(null, {
    status,
    headers: {
      Location: new URL(targetPath, baseUrl).toString(),
      'Cache-Control': status === 301 ? 'public, max-age=3600' : 'public, max-age=300',
    },
  });
}

export async function onRequest(context) {
  const { request, env, next } = context;
  if (request.method !== 'GET' && request.method !== 'HEAD') return next();

  const url = new URL(request.url);
  const match = resolveDocsMarkdown(url.pathname);
  if (!match) return next();

  if (match.kind === 'md-alias') {
    if (match.directStatic) {
      const direct = await next();
      if (direct.status === 200) return direct;

      const hit = await findMarkdownAsset(env, url, match.candidates, 'HEAD');
      if (hit) {
        await direct.body?.cancel?.();
        await hit.response.body?.cancel?.();
        return redirectTo(url, hit.path, match.redirectStatus);
      }
      return direct;
    }

    const hit = await findMarkdownAsset(env, url, match.candidates, 'HEAD');
    if (hit) {
      await hit.response.body?.cancel?.();
      return redirectTo(url, hit.path, match.redirectStatus);
    }
    return next();
  }

  // HTML docs page: honor explicit `Accept: text/markdown`.
  if (prefersMarkdown(request.headers.get('accept'))) {
    const hit = await findMarkdownAsset(env, url, match.candidates, request.method);
    if (hit) {
      const headers = new Headers(hit.response.headers);
      headers.set('Content-Type', 'text/markdown; charset=utf-8');
      headers.set('Content-Location', hit.path);
      appendVary(headers, 'Accept');
      headers.append('Link', LLMS_LINK_HEADER);
      return new Response(request.method === 'HEAD' ? null : hit.response.body, {
        status: 200,
        headers,
      });
    }
    // Missing page or `_redirects` alias (e.g. `/docs/users/guide/`): let Pages
    // serve the redirect or 404 as usual.
    return next();
  }

  const response = await next();
  if (
    response.status === 200 &&
    (response.headers.get('content-type') || '').toLowerCase().includes('text/html')
  ) {
    const out = new Response(response.body, response);
    appendVary(out.headers, 'Accept');
    out.headers.append('Link', LLMS_LINK_HEADER);
    return out;
  }
  return response;
}
