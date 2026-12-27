// Locale-aware docs search index, fetched lazily alongside /search-index.json
// when the header search box is first used.
import type { APIRoute } from 'astro';
import { pathsForLocales } from '../../i18n/paths.mjs';
import { defaultLang, type Lang } from '../../i18n';
import { buildNav, getDocsFor } from '../../lib/docs';

export function getStaticPaths() {
  return pathsForLocales((lang) => [{ params: {}, props: { lang } }]);
}

function stripMarkdown(md: string): string {
  return md
    // Drop fenced code blocks (keep inline code tokens, drop big boilerplate fences)
    .replace(/```[\s\S]*?```/g, ' ')
    // Strip markdown images & unwrap links
    .replace(/!\[[^\]]*\]\([^)]*\)/g, ' ')
    .replace(/\[([^\]]+)\]\([^)]*\)/g, '$1')
    // Strip HTML tags
    .replace(/<[^>]+>/g, ' ')
    // Strip headings markers, quotes, lists, emphasis, tables
    .replace(/^[#>*\-\s|]+/gm, ' ')
    .replace(/[*_`~]+/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

function extractHeadings(md: string): string[] {
  const out: string[] = [];
  for (const line of md.split('\n')) {
    const m = /^#{2,3}\s+(.+?)\s*#*\s*$/.exec(line);
    if (!m) continue;
    const text = m[1].replace(/\[([^\]]+)\]\([^)]*\)/g, '$1').replace(/[*_`]/g, '').trim();
    if (text && !/^for agents$/i.test(text)) out.push(text);
  }
  return out;
}

export const GET: APIRoute = async ({ props }) => {
  const lang = ((props as { lang?: Lang })?.lang ?? defaultLang) as Lang;
  const docs = await getDocsFor(lang);
  const nav = buildNav(docs);
  const sectionTitles = new Map(nav.map((s) => [s.section, s.title]));

  const payload = docs.map((d) => {
    const raw = d.entry.body ?? '';
    // Drop the leading H1 from the searchable body so title isn't duplicated.
    const withoutH1 = raw.replace(/^#\s+.+$/m, '');
    const body = stripMarkdown(withoutH1).slice(0, 1400);
    return {
      slug: d.slug,
      title: d.title,
      section: sectionTitles.get(d.section) ?? '',
      description: d.description || body.slice(0, 140),
      headings: extractHeadings(raw),
      body,
    };
  });

  return new Response(JSON.stringify(payload), {
    headers: { 'Content-Type': 'application/json; charset=utf-8' },
  });
};
