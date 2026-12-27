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

// Recognized open licenses in the catalog. A custom or missing project license
// cannot be inferred from the absence of a proprietary flag.
const openLicenses = new Set([
  'AGPL-3.0', 'AGPL-3.0-only', 'AGPL-3.0-or-later', 'Apache-2.0',
  'BSD-2-Clause', 'BSD-3-Clause', 'CC-BY-SA-4.0', 'CPAL-1.0',
  'GPL-2.0', 'GPL-2.0-only', 'GPL-2.0-or-later', 'GPL-3.0', 'GPL-3.0-only', 'GPL-3.0-or-later',
  'GPL-3.0-with-OpenSSL-exception', 'LicenseRef-PyMOL-Open-Source',
  'ImageMagick', 'LGPL-2.1-only', 'LGPL-2.1-or-later', 'LGPL-3.0-only', 'LGPL-3.0-or-later',
  'MIT', 'MPL-2.0', 'OFL-1.1', 'Zlib',
]);

function licenseFilter(app) {
  const label = app.license?.label?.trim();
  if (app.proprietary || /(?:^|[\s(])(?:LicenseRef-)?Proprietary(?=$|[\s)])/i.test(label || '')) {
    return 'proprietary';
  }
  if (!label) return;
  const ids = label.replace(/\s+WITH\s+[\w.-]+/g, '').split(/[\s()]+/)
    .filter((id) => id && id !== 'AND' && id !== 'OR');
  if (ids.length && ids.every((id) => openLicenses.has(id))) return 'open-source';
}

export function GET() {
  const apps = loadApps().map((a) => ({
    id: a.id,
    name: a.name,
    ...(a.names && Object.keys(a.names).length ? { names: a.names } : {}),
    summary: a.summary || '',
    section: a.section || a.category || 'utilities',
    sections: a.sections,
    license: licenseFilter(a),
    arches: a.arches,
    tags: a.tags ?? [],
    icon: a.iconThumb || a.icon || '',
    approved: a.upstreamApproved ? 1 : 0,
  }));

  return new Response(JSON.stringify(apps), {
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
}
