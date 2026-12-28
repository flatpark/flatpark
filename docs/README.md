# FlatPark documentation

FlatPark is a signed Flatpak remote for Linux desktop apps. Every app is the
vendor's own release, fetched at install time and run in a sandbox.

The first part of each page briefly explains the rules and why they exist.
Detailed instructions for packaging and review agents (commands, edge cases,
examples and full checklists) go under `## For agents`. The site collapses
that section by default. The same files are rendered at [flatpark.org/docs](https://flatpark.org/docs/).
The site also serves Markdown through `Accept: text/markdown` and `.md`
URLs, with an index at [llms.txt](https://flatpark.org/llms.txt) and the
combined documentation at [llms-full.txt](https://flatpark.org/llms-full.txt).

- [Users](users/README.md): installing apps, permissions, getting help.
- [Developers](developers/README.md): your app on FlatPark, and instant updates from your releases.
- [Packagers](packagers/README.md): adding and maintaining apps.
- [Reviewers](reviewers/README.md): how PRs are checked and tested.
- [Reference](reference/README.md): records and lookup tables.
- [Project](project/README.md): what FlatPark is, its policies and rules.

## For agents

- Preparing a PR: include the mandatory
  [AI assistance disclosure](packagers/submitting.md#open-the-pr) in the draft
  and final PR body, even if no AI was used.
- Packaging an app: follow the [packaging playbook](packagers/playbook.md); each
  step links to the page that holds its rules.
- Finding apps to package: [finding apps](packagers/finding-apps.md).
- Something doesn't work in the sandbox: [common problems](packagers/solutions/README.md),
  and the checklist for the app's stack in [by stack](packagers/solutions/by-stack.md).
- Testing a package or a change to one: the [testing playbook](reviewers/testing-playbook.md);
  for a runtime upgrade or a prebuilt re-cut, [batch changes](reviewers/batch-changes.md).
- Reviewing a PR: follow the [review runbook](reviewers/review-runbook.md).
- Sorting a new issue, and what each label means: [issues and labels](reviewers/issues.md).
- Installing a PR's build from its test repository and trying what it's waiting on, approving its CI, opening its test build (the triage team): [triage](reviewers/triage.md).
- A fix for a listed app: add a row to the [incident list](reference/incidents.md).
- Removing an app: add its row to [de-listed apps](reference/delisted.md); check
  the same page before proposing or packaging one.
- Listing an app Flathub also carries: add its row and reason to
  [apps also on Flathub](reference/flathub-overlap.md).
- After a run: [cleaning up](packagers/cleanup.md).
- How decisions are made: [principles](project/principles.md) and
  [governance](project/governance.md).
- Editing a page: keep the part above `## For agents` brief and put detail
  below it; a page with no agent detail has no such heading. Before adding a
  section, look for the page and heading that already cover the topic and
  extend that one, so a rule lives in one place and other pages link to it.
- Writing style: use clear, concise and natural language. Avoid unnecessary
  em dashes, rhetorical language, repetition and promotional wording. Write
  Chinese translations idiomatically while preserving the original meaning.
  Wording-only edits must preserve technical requirements, project policies,
  document structure and agent instructions.
- Link between pages with relative `.md` paths. The site rewrites them, and the
  build fails on a link to a page that doesn't exist.
- An example package cited in a page is one with `catalog.upstream_approved: true`,
  preferably one whose upstream uses publish-action, so the example isn't
  de-listed from under the page. A pattern no approved app has may cite the
  app that has it.
