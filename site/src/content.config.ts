import { defineCollection, z } from 'astro:content';
import { glob } from 'astro/loaders';

// The docs library is the repo's top-level `docs/`, read in place: agents read
// those files from the repo and the site renders the same files, so there is
// nothing to sync. `internal/` (operations notes) and `specs/` (plans being
// worked through) stay in the repo and are never published.
//
// The id is the path without `.md`, kept verbatim. The default id generator
// slugifies (lowercasing `zh-Hans`, dropping the dot in `guide.zh-Hans`), and
// `src/lib/docs.ts` needs the real path back to find a page's locale, its
// section and the file to link for editing.
const docs = defineCollection({
  loader: glob({
    pattern: ['**/*.md', '!internal/**', '!specs/**'],
    base: '../docs',
    generateId: ({ entry }) => entry.replace(/\.md$/, ''),
  }),
  // The title is the page's own `# H1`, so the file reads the same on GitHub;
  // front matter only carries what the body can't.
  schema: z.object({
    description: z.string().optional(),
    order: z.number().default(0),
    publish: z.boolean().default(true),
  }),
});

// News posts: `news/` at the repo root, one file per post, named
// `<YYYY-MM-DD>-<slug>.md` (see `src/lib/news-paths.mjs`). Like the docs, the
// title is the post's `# H1` and a translation sits next to it. `news/README.md`
// tells contributors how to write one and is not a post.
const news = defineCollection({
  loader: glob({
    pattern: ['*.md', '!README.md', '!README.*.md'],
    base: '../news',
    generateId: ({ entry }) => entry.replace(/\.md$/, ''),
  }),
  schema: z.object({
    // One line shown in the list, the feed and link previews.
    description: z.string(),
    kind: z.enum(['post', 'announcement', 'weekly', 'rename', 'delisting', 'team']).default('post'),
    // GitHub logins of the authors; shown with their avatars.
    authors: z.array(z.string()).default([]),
    // Apps the post is about, by app id; listed apps get a card under the post.
    apps: z.array(z.string()).default([]),
    // Kept on the home page until this date (YYYY-MM-DD), for notices users
    // should see without visiting /news/.
    pinUntil: z.coerce.date().optional(),
    draft: z.boolean().default(false),
  }),
});

export const collections = { docs, news };
