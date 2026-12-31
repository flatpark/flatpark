// Path rules for news posts, in plain JS so `astro.config.mjs` (the Markdown
// plugin) and the pages share one copy.
//
// A post is `news/<YYYY-MM-DD>-<slug>.md` at the repo root; a translation sits
// next to it as `<YYYY-MM-DD>-<slug>.zh-Hans.md`. The date in the file name is
// the publication date, so the directory lists in order and the front matter
// doesn't repeat it. The URL keeps only the slug: `/news/<slug>/`.
import { splitDocId } from './docs-paths.mjs';

const NAME = /^(\d{4}-\d{2}-\d{2})-([a-z0-9][a-z0-9-]*)$/;

/**
 * Parse a post id (its file name without `.md`) into its English id, locale,
 * date and slug; null when the name doesn't follow the pattern.
 */
export function parseNewsId(id) {
  const { base, lang } = splitDocId(id);
  const m = NAME.exec(base);
  if (!m) return null;
  return { base, lang, date: m[1], slug: m[2] };
}

/** English site URL of a post, from its English id. */
export function newsUrl(base) {
  const parsed = parseNewsId(base);
  return parsed ? `/news/${parsed.slug}/` : '/news/';
}
