# News

Posts for [flatpark.org/news](https://flatpark.org/news/): announcements,
weekly reports, app renames and removals, new members, and longer articles.
The site renders the files in this directory; this README is not a post.

## Writing a post

One file per post, named `<YYYY-MM-DD>-<slug>.md`. The date is the publication
date and the slug is the URL: `2027-01-01-what-flatpark-is-for.md` is served at
`/news/what-flatpark-is-for/`. A slug is used once.

```markdown
---
description: One sentence for the list, the feed and link previews.
kind: announcement
authors: [jing2uo]
apps: [com.example.App]
pinUntil: 2027-01-15
---

# Title of the post

Body in Markdown.
```

- `description` is required. The title is the post's `# H1`, as in `docs/`.
- `kind` is one of:

  | Kind | For |
  |---|---|
  | `post` | Articles: what FlatPark is for, how something works, a look back. The default. |
  | `announcement` | Changes users or developers should know about: a new feature, a policy change, a key rotation. |
  | `weekly` | The weekly report: new apps, notable updates, fixes. |
  | `rename` | An app's id changes. Say the old and new id and what a user has to do. |
  | `delisting` | An app is removed. Give the reason from the [listing policies](../docs/project/policies.md#de-listing) and add its row to [de-listed apps](../docs/reference/delisted.md) in the same PR. |
  | `team` | Someone joins or leaves the triage team or the maintainers. |

- `authors` are GitHub logins; the page shows their avatars.
- `apps` lists the app ids the post is about. Each one still listed gets a
  card under the post; an id that is no longer listed is skipped.
- `pinUntil` keeps the post on the home page until that date. Use it for
  renames, removals and other notices users should see without visiting the
  news page, and keep it short (two weeks at most).
- `draft: true` keeps the post out of the published site; `npm run dev` in
  `site/` still shows it.

Link to docs and other posts with relative `.md` paths
(`../docs/users/setup.md`, `2027-01-01-what-flatpark-is-for.md`). The site
turns them into site URLs, and the build fails on a link to a file that
doesn't exist.

## Translations

A translation sits next to its post with the locale before `.md`:
`2027-01-01-what-flatpark-is-for.zh-Hans.md`. It needs only `description` and
the body; `kind`, `authors`, `apps` and `pinUntil` come from the English post.
An untranslated post is shown in English with a note.

## Style

The [writing style](../docs/README.md#for-agents) of the docs applies: plain,
concise, no promotional wording. A notice says what changed, who it affects and
what they need to do, in that order.
