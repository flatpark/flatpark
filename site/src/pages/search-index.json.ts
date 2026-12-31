// The catalog, trimmed to what the header type-ahead needs, as one static file.
//
// Fetched lazily on first use rather than inlined into every page: the payload
// grows with the catalog and would otherwise be paid for on every navigation,
// while as its own URL it is fetched once and then served from the HTTP cache.
//
// Locale-independent on purpose — summaries and tags come from upstream
// metainfo and are not translated. What differs per locale the client resolves
// against a per-page table (see Base.astro): the category *label* from the
// slug, and the name from `names`, the translations upstream ships keyed by
// site locale. Every name is matched whatever the page's language.
import { loadApps } from '../lib/data.mjs';
import { appClassification } from '../../../scripts/lib/app-classification.mjs';

export function GET() {
  const apps = loadApps().map((a) => ({
    id: a.id,
    name: a.name,
    ...(a.names && Object.keys(a.names).length ? { names: a.names } : {}),
    summary: a.summary || '',
    section: a.section || a.category || 'utilities',
    sections: a.sections,
    license: appClassification(a),
    arches: a.arches,
    tags: a.tags ?? [],
    ...(a.keywords?.length ? { keywords: a.keywords } : {}),
    icon: a.iconThumb || a.icon || '',
    approved: a.upstreamApproved ? 1 : 0,
    stars: a.upstreamStars?.count,
    installs: a.stats?.installs30,
  }));

  return new Response(JSON.stringify(apps), {
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}
