// Atom feed of news posts, newest first, in English. See lib/feed.mjs.
import type { APIContext } from 'astro';
import { loadCatalog } from '../lib/data.mjs';
import { atomResponse, renderAtom, siteOrigin, toRfc3339 } from '../lib/feed.mjs';
import { getNewsFor, newsUrl } from '../lib/news';

export async function GET({ site }: APIContext) {
  const { repo } = loadCatalog();
  const origin = siteOrigin(repo, site?.href);
  const posts = (await getNewsFor('en')).slice(0, 50);
  return atomResponse(
    renderAtom({
      title: `${repo.title || 'FlatPark'}: news`,
      subtitle: 'Announcements, weekly reports, app renames and removals from FlatPark.',
      selfUrl: `${origin}/news.xml`,
      altUrl: `${origin}/news/`,
      origin,
      entries: posts.map((p) => {
        const date = toRfc3339(p.date);
        const link = `${origin}${newsUrl(p.base)}`;
        // The rendered body, minus its `# H1` (the entry has a title), with
        // site links made absolute: feed readers have no base URL.
        const html = (p.entry.rendered?.html ?? '')
          .replace(/^\s*<h1[^>]*>[\s\S]*?<\/h1>/, '')
          .replace(/(href|src)="\/(?!\/)/g, `$1="${origin}/`);
        return {
          id: link,
          title: p.title,
          link,
          published: date,
          updated: date,
          author: p.authors.join(', '),
          categories: [p.kind],
          summary: p.description,
          html,
        };
      }),
    }),
  );
}
