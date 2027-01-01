---
description: The full process an agent follows on every packaging run, from candidate to listed app.
order: 9
---

# Packaging playbook

The ordered steps an agent (or a person) follows to take an app from candidate to
listed. Each step links to the page that holds its rules; this page adds only
the order, the checks an agent must not skip, and the parts with no page of
their own yet. Where this page and a linked page disagree, the linked page wins.

---

## 0. Rules (read every time)

1. **What can be listed and how a package is built** are in
   [can it be packaged?](can-it-be-packaged.md), [what a package is](basics.md)
   and [permissions](permissions.md). Read them; don't work from memory.
2. **Two outward-facing actions need an explicit human OK first:** opening a PR
   on this repository, and posting anything on an upstream repository. Prepare
   everything, show the draft, then wait. Branches, commits, pushes and local
   builds need no OK.
3. **Never open a PR for an app you haven't run** (step 4).
4. **Describe only what our package does.** Never claim upstream is broken,
   needs a workaround, or that we fix their bug: not in manifest comments, PRs
   or upstream messages ([step 6](#6-tell-upstream)).
5. **When workarounds start stacking, stop.** If a package needs a second or
   third workaround to run, report what you found and let the maintainer
   decide; don't keep adding them. The same goes for upkeep you can see
   before starting ([maintenance cost](can-it-be-packaged.md#maintenance-cost)).
6. **De-list on request, no argument.** If upstream says "please don't," remove
   it right away, record it in [de-listed apps](../reference/delisted.md) and
   `config/end-of-life.yml` ([de-listing](../project/policies.md#de-listing)),
   and don't re-post.

---

## 1. Find a candidate

[Finding apps](finding-apps.md): what counts as demand (a Flatpak request on
the app's tracker, 1000+ stars and not on Flathub, Flathub users left behind),
the channels, the Flathub checks, and how to rank by fit. Record demand and prior attempts for
each candidate; the PR and any upstream message use them. Re-run the searches
periodically to catch new requests and releases.

Check the app isn't handled already: not in `registry/`, and not in
[de-listed apps](../reference/delisted.md) unless the condition for its
section is met. A developer who declined, or whose upstream didn't back the
listing, is not asked again; only their own public yes brings the app back.

Before packaging an app from an `[App Request]` issue, follow
[answering an app request](finding-apps.md#answering-an-app-request), including
the tester consent check. Do not claim or start packaging while the request
has `needs-testers`. Once it is ready, check it isn't assigned to someone
else, then comment `/claim` on it; for a row of an `[App Discover]`
scan, comment `/claim <App>` or `/claim <#>`
([claims](../reviewers/issues.md#claims)). Link the issue from the PR:
`Closes #<n>` for a request, `Refs #<n>` for a scan.

## 2. Check it can be packaged

[Can it be packaged?](can-it-be-packaged.md): the official download, what
works in the sandbox, Flathub overlap, the app id, the upkeep
([maintenance cost](can-it-be-packaged.md#maintenance-cost)). Record what you
found; the PR and any upstream message use it.

## 3. Package

Write the files in [what a package is](basics.md) for the download chosen in
[choosing a format](formats/README.md); libraries the runtime lacks come from
[prebuilt](prebuilt.md); grants follow [permissions](permissions.md); known
problems are in [common problems](solutions/README.md). In particular:

- **Pick the runtime** from [choosing a format](formats/README.md#choosing-the-runtime):
  always the current version listed there, never an older one to dodge a
  build break. Moving the catalog to a new version is a
  [batch change](../reviewers/batch-changes.md).
- **Stack recipes and known problems** → [common problems](solutions/README.md),
  and the checklist for the app's stack in [by stack](solutions/by-stack.md).
- **Metainfo** → [what a package is](basics.md#the-metainfo-and-the-version).
  Check upstream metadata and the repository owner's profile. Prefer the
  actual author or official organization display name (GitHub profile
  **Name**, not username); use the username only as a fallback. Never use a generic community or contributors label.
- **Screenshots are part of the package, not an extra.** Look for official
  images first (website, upstream README, store listings) before writing the
  metainfo: another platform's screenshots and promotional images count
  ([what fits](basics.md#the-metainfo-and-the-version)). Only if upstream
  publishes none, keep a screenshot from step 4 and commit it in the app's
  registry directory.

## 4. Test / verify — every run, no exceptions

Run the [testing playbook](../reviewers/testing-playbook.md) on the build
installed from a local repository ([submitting an app](submitting.md#build) has
the build and install steps), and say in the PR what you tested and what you
couldn't. `flatpak kill <id>` after every run, but **leave the test install and
its data in place**: don't uninstall, delete data or remove the remote yet.

Then hand it to the person:

1. Prepare the commit and the PR draft, show the draft, and stop.
2. Ask them to use the app themselves, especially what you couldn't test or
   tested poorly: sign-in, hardware, audio and video, notifications, tray,
   drag and drop, file dialogs, their own desktop. Name those points.
3. If they find a problem, fix it, rebuild, reinstall and test again; the
   install stays until they are done.
4. When they say it's fine, rewrite the PR body once, in the format of
   [submitting an app](submitting.md#open-the-pr). It describes the final
   package and what was tested on it, not a log of every round.

## 5. Open the PR

Branch, commit and PR body as in [submitting an app](submitting.md#open-the-pr).
One app per PR. When packaging several apps in one run, open each app's PR as
soon as that app is tested, then start the next; a run can end before the batch
does, and unpushed work is lost.
Add the trailer and footer your tool uses for AI-assisted work. Open the PR only
on approval (rule 2).

Once the PR is open, ask whether to clean up what this run left on the machine,
and list it: the local branch and worktree, the test install, its data and
remote, downloads and build output, and anything the app created in the home
folder. Remove it only on a yes, as in [cleaning up after a run](cleanup.md).
Delete only the local branch; the remote branch stays until the PR is merged.

## 6. Tell upstream

Once the package is live and you have used it, tell the developer. We have
made a Flatpak install for their app; if they're happy with it, a link from
their README or download page sends users to it and saves them and their users
work. If they'd rather not have it, it is removed.

- **Check [#379](https://github.com/flatpark/flatpark/issues/379) first.** It
  tracks upstream contact for every app without a shield; an upstream already
  asked keeps its thread. A `commenter:<you>` search on the upstream repository
  finds earlier asks the issue doesn't list.
- **Always a new issue** on the app's own tracker, even when a Flatpak request
  already exists there; link to that one. With no tracker or issues turned off,
  use the maintainer's public channel and say why you're writing there.
- **Short and plain.** A few sentences, no slang, no emoji. Long template
  letters read as spam and have drawn objections.
- **Only what our package does.** Never say upstream is broken, needs a
  workaround, or that we fix their bug. Before any comparison with their own
  build, check current upstream: we once told a maintainer our zypak setup
  "sidesteps their `--no-sandbox` launch bug", which that same maintainer had
  fixed months earlier. When in doubt, leave the comparison out.
- **Nothing about it being temporary,** no "stopgap", no "in the meantime", and
  nothing about the app's history on Flathub. Don't call FlatPark a home for
  "apps not on Flathub", and don't call a Modified package unmodified: say what
  its page says.

The message says, a sentence or two each:

1. what we did: <App> is on FlatPark, installed from their official
   <artifact> at install time and updated automatically from their releases;
2. how to install it, and the app's page;
3. that our own testing is partial, and issues or PRs on the packaging are
   welcome; they can also send PRs to the package freely;
4. the ask: if they're happy with it, link FlatPark as an install option in
   their README, docs or download page;
5. the exit: if they'd rather it weren't listed, say so and it is removed; if
   they're happy for it to stay, saying so publicly adds a developer-approved
   shield to its page.

`@`-mention the maintainer once, at the ask.

~~~markdown
Hi @<maintainer>, I've packaged <App> on [FlatPark](https://flatpark.org), a
Flatpak remote for apps that ship their own Linux builds. It downloads your
official <artifact> from your releases at install time and follows new
releases automatically.

```sh
flatpak remote-add --if-not-exists flatpark https://dl.flatpark.org/flatpark.flatpakrepo
flatpak install flatpark <app-id>
```

App page: https://flatpark.org/apps/<app-id>/

I've only tested the main features myself, so issues or PRs on the packaging
are very welcome. If you're happy with it, a link to FlatPark as an install
option in your README would help your Linux users find it. If you'd rather it
weren't listed, say so and I'll remove it; if you're happy for it to stay, a
reply here lets me mark it developer-approved.
~~~

Draft it, show it, and post only on approval (rule 2). Don't post again after
a no.

## 7. On the developer's reply

- **Approves in public:** set `catalog.upstream_approved: true` and add the row
  to [upstream approvals](../reference/upstream-approvals.md)
  ([how](../developers/your-app.md#for-agents)).
- **Asks for a change:** apply it as asked, in its own PR
  ([permissions](permissions.md#when-the-developer-has-asked)).
- **No:** remove the app right away; don't argue and don't ask again.
- **A correction** (an inaccurate claim, say): acknowledge it plainly, fix the
  repository (manifest comments, wrapper, PR body) and the message, then reply
  with a link to the fix.

## 8. Keeping it up

- **Updates are automatic.** `update-check` runs every resolver twice a day,
  and apps whose upstream uses publish-action update within minutes. No version
  is bumped by hand.
- **A new upstream file that doesn't unpack opens an issue.** The pin is held,
  so users stay on the last version that installs, and `scripts/ci/alert.sh`
  opens a `ci-alert` issue naming the app. Fix `registry/<id>/apply_extra.sh`,
  check it with `./scripts/check-apply-extra.sh <id>`, and the next run closes
  the issue. A failed `publish` opens the same kind of issue.
- **A resolver that fails is reported, not skipped.** Its app stays on the
  current pin, the run turns red, and one summary issue (`update-check/resolvers`)
  is rewritten with that day's list on every run and closed when all pass. Fix
  the listed resolvers together in one PR. To reproduce one, run only its
  `update.command` in `registry/<id>/` with `GITHUB_TOKEN=$(gh auth token)`;
  without a token, resolvers that call the GitHub API share an anonymous
  60-per-hour budget and fail. The full `check-updates.sh` downloads payloads.
- **A resolver that quietly picks an old release is reported too.** When
  upstream renames a tag or an asset, a resolver that walks the release list
  can settle on the release already pinned and exit 0. The sweep compares each
  GitHub-hosted pick with upstream's newer releases and lists the ones that are
  behind in `update-check/stale`, rewritten every run like the resolver alert.
  Fix the resolver for the new naming, or, when those releases are skipped on
  purpose, set `update.stale_ignore`
  ([resolve-update.sh](basics.md#resolve-updatesh)).
- **Runtime majors are not bumped by CI.** `runtime-version` and `base-version`
  are pinned by hand; moving the catalog to a new major is a
  [batch change](../reviewers/batch-changes.md).
- **Re-run the searches** in [finding apps](finding-apps.md) now and then for
  new candidates.
