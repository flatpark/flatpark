---
description: What FlatPark accepts, the review bar, and the de-listing process.
order: 3
---

# Listing policies

FlatPark hosts apps that ship a public, stable release URL and can be packaged as
[extra-data](trust.md). These are the rules for getting listed and staying
listed.

## What we host

Any app with an official, prebuilt Linux download at a stable public URL: an
installer, `.deb`, `.rpm`, tarball, zip or AppImage. When a package is added or
updated, CI downloads the file once to record its checksum and size; FlatPark
signs the result. Users' Flatpak then downloads the file from the vendor's own
URL at install time. FlatPark's own storage holds only the small package around
it, never the app. AppImages are unpacked offline (their appended filesystem is
read directly, never executed).

FlatPark doesn't build apps from source: an official release makes it
unnecessary, and source builds would cost CI time and storage for every update.
We assume that people install an app because they trust its developer. When an
app people want has no official Linux release, needs a complex build, or only
installs through an individually maintained installer, a public
[build repository](../packagers/basics.md#build-repositories) may publish the release instead,
built the way upstream builds it, unmodified and within upstream's licence; the
package uses that release as extra-data like any other download. Upstream
doesn't know about these builds, so the package's support links point at the
build repository, or at least at FlatPark, never at upstream.

**Open-source apps run exactly as upstream ships them.** Nothing is injected into
the app's process, including through `LD_PRELOAD` shims. No files are patched
or replaced. A wrapper may set environment variables or launch flags, and
missing libraries may be added, but if an open-source app can't work in the
sandbox without injected
code, the fix belongs upstream and the app isn't listed until then. Reports go
to FlatPark, which passes the app's own bugs on to upstream; an app whose
upstream approved the package takes them directly, and an app from a build
repository sends them to that repository. **Closed-source apps** may carry an adaptation when there is no other
way to make a feature work; it is reviewed, the app's page shows it, and the
description says plainly what it is and why.

Neither toolkit nor license is a barrier to listing. **Electron and Tauri apps
are welcome** (both are already in the registry), as are **closed-source apps**. If
upstream publishes a `.deb`, `.rpm`, tarball, zip, or official installer, it can
be packaged here.

## Requirements

- A **stable, public release URL** for the official build (not behind a login).
- An **AppStream metainfo** file (`<id>.metainfo.xml`) with id, name, summary,
  license, and at least one description paragraph.
- The **id matches reverse-DNS** and the registry directory name.
- The **current runtime major**, listed in
  [batch changes](../reviewers/batch-changes.md#current-runtimes). Pinning an
  older major to work around a build break is not accepted.
- The **tightest `finish-args`** that still work. Optional capabilities are **not
  granted by default**: leave them out and document the `flatpak override`
  command that enables them in the app's description, so each user decides. A
  permission the app needs to function stays in `finish-args` and is justified
  in the PR. A broad grant (home, host commands) can be the default after
  review, when the app's main feature needs it or leaving it out would take
  more overrides than a user can be expected to manage.
- **Tested before the PR**: the submitter has built the app, installed it,
  launched it and used its main feature, and the PR says honestly what was
  tested and what wasn't.
- A stated **license** for the app.

## Vibe-coded apps

Apps built with AI assistance ("vibe coding") are welcome and get no special
treatment, in either direction. Like every app, they are judged on what they
do, how well they do it, whether people want them (requests, bug reports,
users) and whether they are developed and released normally. Star counts and
the project's age don't matter.

Working software is sometimes dismissed as "AI slop" in Flathub PRs, on
Reddit and elsewhere online without anyone building it, running it or even
reading the diff. Such labeling is not a substitute for assessing software
quality.

At FlatPark, every submission is built, installed, launched and reviewed
against the requirements above. We judge the package itself, regardless of
which tools were used to write it.

We openly use these tools ourselves. We encourage the use of AI agents for
rigorous testing, thorough documentation and automated maintenance. FlatPark
already uses AI in its own review and update pipeline. The same quality
standards apply regardless of who or what did the work.

## Review

Every submission is reviewed (AI-assisted) against a published
[review runbook](../reviewers/review-runbook.md).
The trust question is **where the bytes you run come from**, not the license:

- FlatPark repackages an **official upstream build, unmodified**: the bytes you
  run are the vendor's own. Code injected into an app's process is rejected for
  open-source apps, and is reviewed and disclosed for closed-source ones.
- Official builds must come from the real upstream/vendor release channel. A
  binary hosted on a submitter's personal account or a mirror, or one rebuilt or
  patched during packaging, is rejected.
- Every download is pinned by `sha256` and size, so a build cannot silently
  swap it.
- Permissions that reach outside the sandbox (running host commands, the whole
  host filesystem) must be declared and argued in the PR, and a maintainer
  reviews them. They are granted only when the app's feature needs them, and
  the app page marks them with a warning.
- Review looks for obvious malicious behaviour in what is shipped: persistence,
  miners, reverse shells, packaging that downloads and runs unpinned code
  (what the unmodified app downloads for itself, such as updates, game files or
  the tools it needs, is the app's own behavior). It doesn't audit the app's
  source.
- **Non-FOSS is allowed.** Openness is not a requirement. We reject apps based
  on their purpose, not their license: piracy, malware, trademark impersonation,
  or anything illegal to distribute.
- **Copyright of what an app reaches isn't reviewed.** An app that can find,
  stream or download content without its rights holders' licence is listed
  when it is openly published on its own repository (GitHub, for example) and
  users download its official releases there. Its PR says that it carries this
  copyright risk. Piracy means the app's own download is an unlicensed copy
  (a cracked build, a repack), not what the app can reach.
- **Security testing tools are allowed.** Scanners, proxies, exploit frameworks,
  web-shell managers and similar tools are listed like any other app; how they
  are used is up to the user. What is never listed is malware: an app with
  hidden behavior that can harm the person who installs it, such as a backdoor,
  data theft or a miner, whatever the app claims to be for.

## De-listing

An app leaves FlatPark when:

- **its developer asks.** The developer's word is final: we remove the app, no
  argument;
- **upstream has stopped:** development ended, the repository was deleted, or
  the official download is gone;
- **a release is malicious** or damages users' systems; it is removed at once
  ([security](security.md));
- **a rights holder or a takedown asks.** A clear notice from a rights holder
  asking us to remove an app, or a DMCA or similar takedown against its
  upstream, removes it at once;
- **its main feature can't work in the sandbox** and can't be fixed. An app
  that works with some features missing can stay, and its description says
  what doesn't work (a proxy client without TUN mode, for example).

An app is **never** de-listed for how it was written, what toolkit it uses, or
because someone on the internet called it slop.

When an app on FlatPark later appears on Flathub, what happens depends on who
stands behind each listing:

- **The developer approved the FlatPark listing:** it stays, unless the
  developer asks for it to be removed.
- **We packaged it without the developer's approval** (we didn't ask, or
  couldn't reach them), **and the developer then publishes it on Flathub:** we
  de-list it ([de-listed apps](../reference/delisted.md#upstream-ships-it-on-flathub)).
- **A credible third party publishes it on Flathub**, someone who isn't the
  developer but can speak for the app (a project member, for example): we
  weigh it case by case, by what our package still offers next to theirs.

Upstream's own Flatpak outside Flathub, a repository or `.flatpak` bundles, is
not a reason to de-list an app.

To remove an app, a PR deletes its directory from the registry, says why,
linking the request or issue, adds the app's row to
[de-listed apps](../reference/delisted.md), and gives it an entry in
`config/end-of-life.yml` ([end of life](../reference/infrastructure.md#end-of-life)).
Once it is merged, the app is gone from the catalog, and installed copies get
an end-of-life notice with the reason on their next `flatpak update`. A
renamed app is replaced by its new id instead, and the user's data moves with
it. Copies that stay installed keep working until the user uninstalls them.
The weekly `cleanup` job drops the old refs from the repository 200 days
later, or at once for a malicious release or a takedown.
