// Locale-aware access to news posts (the `news` content collection).
//
// English is the source, as with the docs: a translation replaces its post
// under that locale, and an untranslated post renders its English body under
// the localised URL, so every locale lists the same posts.
import { getCollection, type CollectionEntry } from 'astro:content';
import { defaultLang, type Lang } from '../i18n';
import { newsUrl, parseNewsId } from './news-paths.mjs';

type Entry = CollectionEntry<'news'>;

export type NewsKind = Entry['data']['kind'];

export interface Post {
  /** English id: `2027-01-01-why-flatpark`. */
  base: string;
  slug: string;
  /** Publication date, YYYY-MM-DD. */
  date: string;
  title: string;
  description: string;
  kind: NewsKind;
  authors: string[];
  apps: string[];
  pinUntil?: string;
  /** Whether this locale has its own translation. */
  translated: boolean;
  entry: Entry;
  /** The file this locale renders, relative to the repo root. */
  file: string;
}

function titleOf(entry: Entry): string {
  const m = /^#\s+(.+?)\s*#*\s*$/m.exec(entry.body ?? '');
  return m ? m[1].replace(/[*_`]/g, '') : entry.id;
}

// Drafts stay out of a production build but show in `astro dev`, so a writer
// can preview one.
const visible = (e: Entry) => !e.data.draft || import.meta.env.DEV;

/** Every published post as it reads in `lang`, newest first. */
export async function getNewsFor(lang: Lang): Promise<Post[]> {
  const english = new Map<string, Entry>();
  const translated = new Map<string, Entry>();
  const slugs = new Map<string, string>();
  for (const entry of (await getCollection('news')).filter(visible)) {
    const parsed = parseNewsId(entry.id);
    if (!parsed) {
      throw new Error(`news/${entry.id}.md: name it <YYYY-MM-DD>-<slug>.md (lowercase slug)`);
    }
    if (parsed.lang === defaultLang) {
      const other = slugs.get(parsed.slug);
      if (other && other !== parsed.base) {
        throw new Error(`news/${entry.id}.md: slug "${parsed.slug}" is already used by news/${other}.md`);
      }
      slugs.set(parsed.slug, parsed.base);
      english.set(parsed.base, entry);
    } else if (parsed.lang === lang) {
      translated.set(parsed.base, entry);
    }
  }
  return [...english.entries()]
    .map(([base, en]) => {
      const own = translated.get(base);
      const entry = own ?? en;
      const { date, slug } = parseNewsId(base)!;
      return {
        base,
        slug,
        date,
        title: titleOf(entry),
        description: entry.data.description,
        // Front matter that isn't prose follows the English post, so a
        // translation can't drift from it.
        kind: en.data.kind,
        authors: en.data.authors,
        apps: en.data.apps,
        pinUntil: en.data.pinUntil?.toISOString().slice(0, 10),
        translated: Boolean(own),
        entry,
        file: `news/${entry.id}.md`,
      };
    })
    .sort((a, b) => b.date.localeCompare(a.date) || a.slug.localeCompare(b.slug));
}

/** The post pinned to the home page today, if any: the newest one. */
export function pinnedPost(posts: Post[], today = new Date().toISOString().slice(0, 10)): Post | null {
  return posts.find((p) => p.pinUntil && p.date <= today && today <= p.pinUntil) ?? null;
}

/** A date as the reader's locale writes it. */
export function formatDate(date: string, htmlLang: string): string {
  return new Intl.DateTimeFormat(htmlLang, { year: 'numeric', month: 'long', day: 'numeric', timeZone: 'UTC' }).format(
    new Date(`${date}T00:00:00Z`),
  );
}

export { newsUrl };
