---
description: The ordered checks every incoming pull request is reviewed against.
order: 1
---

# Review runbook

How a maintainer reviews a PR from someone else: a new app, or a change to a
package, sent by a contributor or an app's developer. An AI agent runs this top
to bottom; a human merges.

It is not run on a maintainer's own PRs, where the PR's account of what was
tested and the CI checks are the record, and not on upstream version bumps,
which CI merges after the unpack check.

**How to run it:** for "review PR #N", copy the [template](#review-template) into
your working notes, then work the phases in order, filling one row at a time with
verifiable evidence (command output, `file:line`, a hash, a URL). The output is
the filled template plus a drafted PR comment. **The reviewer recommends only —
it never merges or publishes.**

> **Rule of engagement — never execute untrusted code.** No running `install.sh`,
> manifest `build-commands`, the app, `npm`/`pip`, or any shipped binary/script/
> installer. Static analysis only. Download artifacts as **bytes** into an
> isolated temp dir, inspect before extracting, and run nothing inside. If a
> decision genuinely needs execution to resolve, escalate to a human.

The rules it applies are in the [packager docs](../packagers/README.md) and the
[listing policies](../project/policies.md); this runbook is how a PR is checked
against them. It layers on top of `.github/workflows/pr-checks.yml` (which
validates descriptors, tests, dead-link-checks, runs selected update resolvers
with a read-only token, and does a no-secrets fork build) and the
`scripts/audit-descriptor.mjs` guardrails — this runbook owns the judgment
calls CI can't make. Running the app is the packager's part, recorded
in the PR against the [testing playbook](testing-playbook.md); the reviewer
checks that record, not the app.

## Provenance-based trust model

License is **not** the trust axis — it is compliance input only. Non-FOSS is
allowed (the registry ships proprietary broker apps). Every package is an
official upstream build fetched as extra-data; FlatPark doesn't build apps from
source (the rare [build repository](../packagers/basics.md#build-repositories)
is a maintainer's call, outside this runbook; check that its support links point
at that repository, not upstream). What matters is **where the bytes you run come from**, and
whether what is shipped does anything obviously malicious. The review doesn't
audit the app's source; a full audit would cost far more than it finds.

Every acceptable submission meets the **base requirements**:

1. **Official download source** — every `extra-data`/`archive` URL is on the
   vendor's official domain or the genuine upstream repository, not the
   submitter's account or a mirror.
2. **Unmodified repackage** — `build-commands` only install the wrapper, desktop
   file, metainfo, icon and an `apply_extra` that unpacks the official download;
   no patch, `sed` or recompile of the payload; the shipped artifact is what the
   official URL serves. *External* sandbox adaptation is allowed: wrapper env
   vars, a library the runtime lacks (a `flatpark/prebuilt` stack or a second
   download, both as `extra-data` — never built or unpacked into the ref; see
   Phase 3), `PATH` scripts that forward host commands — review those as code, since
   they run. **Code injected into the app process** (an `LD_PRELOAD` shim, a
   patched or replaced upstream file) is not external adaptation: an open-source
   app that needs it is rejected (the fix belongs upstream), and a proprietary
   app may carry it only when its metainfo description says plainly what is
   injected and why (`com.schwab.thinkorswim`). The base app's stock
   `zypak-wrapper` is not injected code and needs no `packaging:` entry; a
   package's own preload or a patched zypak is
   ([zypak](../packagers/solutions/sandboxes-and-updaters.md#chromium-and-electron-zypak)).
   **Upstream's own install steps are not a modification**: when upstream
   documents a manual Linux install (prerequisites, a second official package,
   its setup script), `apply_extra` may automate those steps with official
   downloads. Upstream's setup script run unmodified may replace or write files
   in the vendor tree as its guide directs. That is Adapted, not a file change
   ([permissions](../packagers/permissions.md#declaring-changes-to-how-the-app-runs)).
   Check each step against upstream's guide and script at the release tag.
   Anything they don't direct is still a change.
3. **Pinned bytes** — sha256 (+ size for extra-data).

Then place it in a tier:

- **Tier 1 — open-source app.** The base requirements, plus: nothing injected
  and no file changed (the fix belongs upstream), and the IOC scan of Phase 5
  over what is shipped. Glance at the source for obvious red flags when
  something in the artifact looks wrong; it is not audited.
- **Tier 2 — closed-source app.** The base requirements only: provenance is
  the whole check, since the code can't be read.
- **Tier 3 — opaque third-party / submitter-built binary.** Not an official
  upstream release. **Reject.**

## Phases

### Phase 0 — Rules of engagement (safety)
Static-only; nothing executed. Artifacts downloaded as bytes into an isolated
temp dir; inspect-before-extract (traversal/symlink/setuid); extract
`--no-same-owner --no-same-permissions`; run nothing. Read-only `gh`. Execution
needed to decide → escalate to a human.

### Phase 1 — Scope & classification
Classify: new app (`registry/<id>/`) / existing-app change / infrastructure.
**High-scrutiny surface (STOP if anyone but a maintainer touches it):** `.github/`,
`scripts/`, `config/` (except `config/collections.yml`), signing config, and — for an app that **already exists on
the base commit** — its `resolve-update.sh` or `update.command` (defined in the
app's `registry/<id>/flatpark.yml`). These can execute with a repo-write token
on `main` (`update-check.yml` runs
`contents: write` + `pull-requests: write`; `check-updates.sh` invokes
`update.command` with `bash -c`).

`config/collections.yml` is site-only data that CI renders and never runs, so a
packager adding their app to a collection (or proposing one) is routine: check
the membership fits the collection and the text reads right.

A resolver added inside a **brand-new** `registry/<id>/` directory is the normal
submission flow, not a high-scrutiny event: every new app must bring one. Its
intended output is that app's own pin. It runs before merge in `pr-checks`
(`resolver-check`, with a read-only token), and can run after merge in the
update workflows on `main`, with a repo-write token.
It still gets read as code in Phase 4.2 — the distinction is that a contributor
may bring their own resolver but never edit one the repo already trusts.
Identify the changed app id(s).

A new app whose id or upstream appears in [de-listed apps](../reference/delisted.md)
comes back only on the condition its section names: a Declined or "didn't back
it" app needs the developer's own public yes, linked in the PR (a PR from the
developer is that yes); a stopped or broken one needs the PR to say what
changed. Without that, request changes.

A new app that Flathub already carries is checked against
[apps already on Flathub](../packagers/can-it-be-packaged.md#apps-already-on-flathub),
whatever the PR body says about it. Search
[flathub.org](https://flathub.org) by the app's **name**, not only its id: the
ids often differ (`org.ajsmith.RegistrySpy` on Flathub, `io.github.andyjsmith.RegistrySpy`
here). For a hit, read the verification status
(`https://flathub.org/api/v2/verification/<id>/status`), who commits to its
manifest repository, and its version against upstream's latest. Then:

- **The developer publishes it there** (verified, or upstream's maintainers
  commit to the manifest): request changes, unless the developer asked for the
  FlatPark listing (linked in the PR, or the PR is from the developer).
- **A third party publishes it there:** the PR must name a concrete reason
  ours is worth listing too, normally how that package falls short (a missing
  or broken feature, far behind upstream, not working at all). The reviewer
  reports the reason and what Flathub's package actually offers, but doesn't
  judge whether it is enough: the verdict is **NEEDS-HUMAN**, and a maintainer
  confirms the reason before merge. The PR also
  adds the app's row to [apps also on Flathub](../reference/flathub-overlap.md)
  with that reason, and the metainfo description says how this package differs
  from Flathub's. A missing reason, row or description → request changes.

Put the Flathub finding in the review's summary at the top, not only in its
row: it decides whether the app is listed at all.

### Phase 2 — Submitter & provenance
Account age, history, social graph, other repos, prior contributions. Source-repo
age and corroboration; commit identity (watch for malformed emails); timeline
plausibility (account → repo → release within hours is a red flag). Emit a trust
tier: established / unknown-but-plausible / throwaway-suspicious. Assign the
artifact provenance tier (1/2/3).

### Phase 3 — Descriptor & manifest static review
- **Source types:** `extra-data` → `sha256` + non-zero `size`; `archive` →
  only the `ayatana-stack` release from `flatpark/prebuilt`, with `sha256`;
  `file` → a local packaging file in `registry/<id>/`, reviewed as part of the
  PR, never with a `url:`; `git` or anything else → reject.
- **What may land in `/app` (→ R2):** everything in `/app` is stored in
  FlatPark's repository, in every published version, so only two things go
  there:
  - the package's own packaging files, from `registry/<id>/` (wrapper,
    `apply_extra`, desktop file, metainfo, icon, small config and scripts the
    package wrote) — no vendored binaries, libraries, fonts or data committed
    there instead of downloaded;
  - [`ayatana-stack`](../packagers/prebuilt.md#archive-module-or-extra-data) as
    a pinned `type: archive` module, the one remote exception: a tray library
    in dozens of apps, stored once.

  Everything else comes in as `extra-data`, fetched on the user's machine at
  install time: the app payload, every other prebuilt stack, Debian pins,
  wheels, fonts. A remote byte in `/app` from any other source (an `archive`,
  a `file` with `url:`, a `git` source, a module built from source, a stack
  other than `ayatana-stack`) → reject, unless the package is in the owner's
  [exceptions](../packagers/basics.md#remote-bytes-in-app); a PR
  asking for such an exception → NEEDS-HUMAN for the owner, never the
  reviewer's call. Being a `flatpark/prebuilt` stack, small, or already used
  by another app as an archive does not make it acceptable.
- **Current runtime:** `runtime`/`runtime-version`, `sdk`, `base-version` and
  any SDK extension branch are the ones in
  [current runtimes](batch-changes.md#current-runtimes) — read that table for
  every review, don't go by memory. A new app, and any change to these fields,
  uses them; no per-app exception. A payload built for an older runtime's ABI
  (Python extension modules for its Python, libraries only the old base has)
  is not a reason to stay behind: upstream rebuilds for the current runtime,
  or the app isn't listed yet ([limits](../packagers/basics.md#limits)).
  Apps already on `main` that are waiting for a batch move are not blocked by
  unrelated changes.
- **Existing stack first:** for every support library or tool the package adds
  (a Debian pin, a second download), check
  [the stack table](../packagers/prebuilt.md#the-stacks). If a stack already
  provides it, ask for that stack instead (as extra-data, unless it is
  `ayatana-stack`), unless a manifest comment says what the app needs that the
  stack leaves out. A Debian package from a signed
  index is a trusted source, but trust alone doesn't make it the right pin.
- **finish-args risk scan:** all [high-risk permissions](../packagers/permissions.md#declaring-high-risk-permissions),
  including direct and indirect host command access, and the amber grants
  covering all of home (`home` or `~`) or writable whole `xdg-config` / `xdg-data`
  are rejected unless declared in `policy.dangerous_permissions` **with a
  justification**. Declared sandbox escapes go to a maintainer (NEEDS-HUMAN),
  who grants them when the app's feature needs them. Warn on `--device=all`,
  `--filesystem=home`, needless `--share=network`. Grant CUPS only if upstream
  grants it or printing is core to the app; prefer the Inhibit portal where supported.
  For CUDA-only packages, flag `--device=all` unless a separate device or
  compatibility need is justified; CUDA compute itself uses `--device=dri`.
  Check the metainfo for the opt-in fallback. ROCm and mixed CUDA/ROCm
  packages may still need the broad grant on older Flatpak versions
  ([GPU compute](../packagers/permissions.md#gpu-compute)).
  For USB and input devices, check the actual device nodes and compatibility
  justification, and whether an applicable narrower override is documented
  ([USB and input devices](../packagers/permissions.md#usb-and-input-devices)).
- **Notifications:** look for [notification test results](testing-playbook.md#notifications-through-the-portal)
  when a package adds or removes `--talk-name=org.freedesktop.Notifications`.
  For a retained grant, record why direct access is needed or what prevented
  verification.
- **Camera, network status, desktop preferences and autostart:** check the
  [camera verification](testing-playbook.md#camera-testing) and
  [app portal test results](testing-playbook.md#app-portal-tests) as applicable
  when a direct device, service or filesystem grant for one of these features
  changes.
- **Development tools on the Sdk:** an IDE, editor or coding agent whose
  features run git or a toolchain should be on the Sdk matching its Platform,
  with read-only git config and `--socket=ssh-auth`, not bundling git and not
  forwarding host commands through scripts of its own
  ([development tools](../packagers/formats/README.md#development-tools)).
  A new bridge script that forwards every host command → request changes.
- **Optional capabilities are opt-in, not pre-granted:** a broad permission that
  the app's *core* feature doesn't need must be absent from `finish-args` and
  instead offered as a `catalog.optional_overrides` entry
  (see `org.electerm.Electerm`). A broad grant kept in `finish-args` needs a
  written justification in the PR body → warn if missing. AI agent apps (AI
  IDEs, coding agents, general agent workspaces) are the exception: they get
  `--filesystem=home` by default, declared
  ([AI agent apps](../packagers/permissions.md#ai-agent-apps)); a missing
  `home` there → request changes.
- **Extensions** (`build.extends`): the audit checks the parent, the extension
  point and the source types ([extensions](../packagers/extensions.md)). Read
  the parent's `finish-args` too: the extension's code runs with all of them, so
  review it as you would a new app with those permissions.
- **Shared extensions** (`build.shared`): no parent; the code runs inside every
  app that declares it, with each one's permissions. The audit checks the
  stand-in it builds against (`<id>.BuildParent.yml`, [extensions](../packagers/extensions.md#shared-extensions));
  read it too, it should stay a stub: a runtime, the extension point and its
  `mkdir`.
- **What was tested:** the PR body says honestly what the submitter built,
  installed, launched and used, and what they couldn't test
  ([testing playbook](testing-playbook.md)). Missing → warn (the reviewer never
  runs it; see Phase 0).
- **Irreversible failure consequences:** for a new listing or significant
  packaging change, check the PR's results against the relevant
  [failure-scenario tests](testing-playbook.md#applications-with-irreversible-failure-consequences).
  Required results missing → `needs-testers`; do not recommend merging until
  confirmed. A failed test needs a fix and retest, not a warning alone.
- **Metainfo developer** ([rules](../packagers/basics.md#the-metainfo-and-the-version)):
  check the actual upstream author or official organization display name
  against project metadata or the GitHub profile's **Name** (not username),
  or the equivalent on another forge. A username is only a fallback when
  a meaningful verified name is unavailable; an
  independent build or mirror owner is not the app's developer. Where
  there is no public repository, verify the vendor or named author.
  Missing, generic, misleading or wrong → request changes.
- **Metainfo description** ([rules](../packagers/basics.md#the-metainfo-and-the-version)):
  the first sentence explains what the app does, it only introduces the app
  and closes with the community-package line, and each complete command
  example is wrapped in `<code>`. Sandbox permissions, `flatpak override`
  commands for this app, mise or SDK extension notes and host setup in it →
  request changes: they belong in `flatpark.yml`.
- **Search metadata** ([rules](../packagers/basics.md#flatparkyml)):
  check that `catalog.tags` and `.desktop` `Keywords=` cover useful search terms
  for their respective search contexts. Flag missing important terms and
  irrelevant or misleading keywords; don't require a fixed number of tags.
- **Category** ([rules](../packagers/categories.md)): `catalog.category` is
  what the app is for, and `catalog.subcategories` lists every subcategory that
  fits and none that only sort of fits. If every subcategory belongs to another
  section, ask whether the category should move there.
- **Screenshots** ([rules](../packagers/basics.md#the-metainfo-and-the-version)):
  a new app has one `default` screenshot whose URL loads and shows this app
  (an official image from any platform, promotional ones included). Open each
  image; don't judge it from the URL or caption. Its host is upstream, a
  `github.com/user-attachments/…` upload, or, only when upstream publishes no
  image at all, a test-run shot committed as `registry/<id>/screenshots/*.png` and linked on
  `main` (that URL 404s until merge: open the file in the PR instead, and
  check it shows no host desktop or personal data; an official image the
  packager missed → warn). None at all
  → the PR body says why; a missing reason, or one that a look at the
  official site or README disproves → warn.
- **Support links** ([rules](../packagers/basics.md#the-metainfo-and-the-version)):
  the audit already checks that `bugtracker` is FlatPark's prefilled bug form
  for the app id, and that `catalog.upstream_issues`, if set, is an https URL
  that is not FlatPark's tracker. Read `help` and `contact` yourself:
  unless upstream approved an open-source package, neither may send users to
  upstream for support (a forum, Discussions, a chat invite). A manual or
  docs page is fine. Wrong → request changes.
- **`policy:` block vs reality:** `proprietary` accurate; `dangerous_permissions`
  covers the finish-args requiring declarations, each with a `reason:` that is
  true and says what the app does with it (it is shown on the app page).
- **build-commands:** read every line; flag network fetch, `curl|bash`, writes
  outside the build dir, and **any modification of the vendor payload/behavior**.
- **source URLs** resolve to genuine upstream (no lookalike / fork).
- **`app-id`** reverse-DNS matches the real vendor (impersonation / typosquat).
- **`update.command`** in the app's `flatpark.yml` is a simple relative script
  path (e.g. `./resolve-update.sh`).
- **The resolver finds the newest release**: `releases/latest`, or a list walk
  that chooses by `published_at`/version (not list position) and says in a
  comment which releases it skips and why. pr-checks' `resolver-check` job
  runs it and feeds its output to `scripts/update/check-stale.mjs`
  ([how to run it locally](../packagers/basics.md#resolve-updatesh)); a red
  job means the resolver failed or its pick is already behind upstream. An `update.stale_ignore`
  carries a comment that the skipped tags really are another product or
  channel.
- download host = official vendor domain / upstream, not the
  submitter's personal namespace.

### Phase 4 — Runtime-behavior scan
Grep manifest + shipped scripts + source for runtime fetch-and-exec (`npm
install`, `pip install`, `curl|wget`, `nc`, download-then-run). **What is judged
is the packaging, not the app.** The question is whether the manifest, wrapper
or shipped scripts add a fetch-and-exec, or change how the app fetches things.
**Allowed (upstream behavior):** the unmodified app downloading what it needs at
run time into its own data/cache dir — its self-updater, game files, runtimes,
plugins, or a helper tool it runs. This holds even when the app pulls the
component unpinned from a third party, as long as packaging does not patch that
behavior, writes stay in the per-app data/cache dir (no host-home), and the
endpoint is the vendor's or the component's official distributor, not a
user-supplied/arbitrary URL. Note it in the review as an observation; it is not
a reject and not a warn. **Rejected:** fetch-and-exec that the *packaging*
introduces as a core mechanism, or packaging that patches the app's own
download/update behavior. Review `update.command`/resolve scripts as code. Note
network endpoints and broad filesystem×network combos.

### Phase 5 — Artifact / binary provenance
- sha256 of the artifact == manifest pin.
- **Inspect without execution, per artifact type:** tar/tar.gz/tgz/tar.zst → list
  entries, reject traversal/symlink-escape/setuid; zip → list with zip tooling,
  same checks; deb/rpm → inspect payload without running maintainer scripts
  (review those statically); shell installer (`.sh`) → static review where
  practical, else treat as an opaque official prebuilt needing stronger
  provenance + human judgment; **AppImage → accepted**: it must be cracked offline,
  never executed — `apply_extra` runs `flatpark/prebuilt`'s `appimage-tools`
  (`appimage-offset` + `unsquashfs -o <offset>`) against the appended SquashFS, with
  **no libfuse and no `./*.AppImage` invocation**. Reject an AppImage recipe that
  runs the stub, wants FUSE, or `--extract`s by executing it.
- **[Tier 1]** nothing injected, no vendor file changed. A file that upstream's
  own setup script, run unmodified per its install guide, replaces or writes is
  not a packaging change (base requirement 2). Confirm it against the guide and
  the script at the release tag before filing it.
- shipped artifact == official download (re-fetch + hash-compare);
  build did not alter the payload.
- Any bundled third-party runtime (node, electron, a JRE, …) hash-verified
  against the real upstream where a canonical artifact exists (compare code
  sections / build-id, as done for `node`); one that can't be matched →
  NEEDS-HUMAN, not PASS.
- IOC scan: persistence (autostart/cron/systemd/`.bashrc`), miners
  (`xmrig`/`stratum+`), reverse shells (`/dev/tcp`, `nc -e`), hardcoded IPs,
  embedded second ELF, RPATH/RUNPATH injection. An RPATH/RUNPATH already in a
  library as upstream ships it (a build-host path such as `/home/<dev>/…/.libs`
  left in the official binary) is not injection. Note it and confirm that the
  wrapper's `LD_LIBRARY_PATH` or bundle-relative paths resolve every `NEEDED`
  entry first. A user's own `--filesystem=home` can't reach another user's
  home. The fix is a report upstream, not a rejection. Injection means the
  packaging or a non-official artifact adds or rewrites the path.

### Phase 6 — Compliance & purpose
Non-FOSS / proprietary is **allowed** — not a rejection reason. Reject only for
purpose/legality: piracy, malware, trademark-infringing impersonation, content
illegal to distribute.

**Copyright of what an app reaches is not reviewed.** A music or video
client, downloader or player that can find, stream or download content its
rights holders haven't licensed (third-party sources, scrapers, plugins) is not
piracy, and is not rejected or sent to NEEDS-HUMAN for it, when the app is
openly published on its own repository (GitHub, for example) and the package
uses its official release. Don't look for licences from the services it
reaches. Check only that the PR body states the copyright risk; if it doesn't,
ask for it (a change request, not a rejection). Piracy here means the shipped
download is itself an unlicensed copy (a cracked build, a repack, a keygen) or
the project was already taken down for infringement. A rights holder's notice
or an upstream DMCA takedown de-lists the app at once
([de-listing](../project/policies.md#de-listing)).

**Security testing tools are allowed.** Scanners, intercepting proxies, exploit
frameworks, web-shell managers, C2 and payload builders, password crackers and
the like are reviewed like any other app. FlatPark provides the tool; what a
user points it at is the user's responsibility, and the same build is
downloadable from upstream. Never reject or flag one for what it can do to
*other* machines.

**Malware is judged from the installing user's side:** behavior that harms the
person who installs the app and that the app doesn't disclose. Backdoors,
persistence, miners, reverse shells or remote control of the user's own machine,
credential or data exfiltration, and code fetched and run without the user
asking for it. A security tool doing its stated job is not malware; the same
tool carrying a hidden backdoor is, and is rejected however legitimate its
purpose (evidence comes from 5.6).

### Phase 7 — Verdict & report
Decide per the rubric. Produce the filled template and a drafted PR comment.
Reviewer recommends only — a human merges.

The posted comment is the record the submitter and maintainer act on, so it
carries everything checked: the per-check table with its evidence, what was
read file by file, the artifact analysis, the reproduction commands, and what
the review doesn't cover. Anything checked but left out reads as unchecked.
Write one document, not working notes plus a shorter comment; a re-review of a
superseding PR gets the full table again. Confirm each finding against the
artifact before filing it, not from a reading of the diff.

## Decision rubric

**AUTO-REJECT (any one):**
- Compliance / legality violation (piracy, malware, trademark, illegal-to-distribute).
  A security testing tool is not one of these, nor a client that can reach
  unlicensed content; see Phase 6.
- A [high-risk permission](../packagers/permissions.md#declaring-high-risk-permissions)
  or declared-amber grant **not** declared in `policy.dangerous_permissions`
  with a justification (declared sandbox escapes → NEEDS-HUMAN).
- A `git` source; an unpinned source (archive/extra-data without sha256;
  extra-data `size: 0`).
- Tier 3 provenance (opaque third-party / submitter-built binary).
- [Tier 1] code injected or a vendor file changed in an open-source app
  (upstream's setup script run unmodified per its install guide is not a change).
- Download source not official, OR packaging patches/recompiles the
  payload, OR shipped artifact ≠ official download. (External adaptation —
  wrapper env, extra libraries as extra-data, `PATH` scripts — is not a modification;
  review it as code.)
- Code injected into the app process (`LD_PRELOAD` shim, patched/replaced upstream
  file) in an **open-source** app; or in a **proprietary** app without a plain
  metainfo disclosure of what is injected and why. The base app's stock
  `zypak-wrapper` is not this.
- AppImage recipe that executes the stub or needs libfuse (offline `unsquashfs` via
  `flatpark/prebuilt` `appimage-tools` is the only accepted path).
- Remote bytes landing in `/app` from anything but the `ayatana-stack` archive
  (another `archive`, a `file` with `url:`, `git`, a source build, any other
  prebuilt stack), unless the package is in the owner's
  [exceptions](../packagers/basics.md#remote-bytes-in-app). Everything else must be `extra-data` — never baked into the ref /
  stored in R2. Vendored binaries or data committed to `registry/<id>/` count
  too.
- A new app, or a change to `runtime`/`runtime-version`/`sdk`/`base-version`,
  not on the [current runtimes](batch-changes.md#current-runtimes).
- Runtime fetch-and-exec of unpinned code introduced by the packaging (manifest,
  wrapper, shipped scripts) as a core mechanism. What the unmodified upstream app
  downloads at run time into its data dir does not count (Phase 4).
- `update.command` that is not a simple relative script path.
- IOC found (traversal / setuid / persistence / miner / reverse-shell / embedded
  payload / RPATH injection; not an RPATH/RUNPATH upstream's official binary already carries).
- Infra/workflow tampering from an external contributor, or an edit to an
  existing app's resolver (a resolver in a brand-new app dir is not tampering).
- Throwaway account **+** Tier-3 binary.

**NEEDS-HUMAN:** a requested exception to extra-data-only (the owner decides) ·
bundled runtimes that can't be matched to upstream · novel permission
needing justification · borderline provenance · unknown source type · shell
installer that can't be statically reviewed · required failure-scenario tests
failed or not yet confirmed (fix and retest, or wait for testers) · a new app
that a third party already publishes on Flathub (a maintainer confirms the
reason it falls short, and the PR records it in
[apps also on Flathub](../reference/flathub-overlap.md)).

**PASS:** clean + trusted + provenance verified for its tier.

## Review template

Copy this per PR and fill it in. Legend: ✅ pass · ❌ fail (hard-reject) ·
⚠️ warn (needs justification) · 👤 needs-human · ➖ N/A. Tier: 1 =
open source · 2 = closed source · ★ = all.

| # | Phase | Check | Tier | Verdict | Evidence (cmd output / `file:line` / hash / url) |
|---|---|---|---|---|---|
| 0 | Safety | Static-only; nothing executed; artifacts handled in an isolated dir | ★ | | |
| 1.1 | Scope | Classified: new app / app change / infra | ★ | | |
| 1.2 | Scope | Touches high-scrutiny surface (`.github/`·`scripts/`·`config/` except `collections.yml`·signing, or an **existing** app's `resolve-update.sh`/`update.command`)? not a maintainer → STOP. A resolver in a brand-new app dir is routine | ★ | | |
| 1.3 | Scope | New app not in [de-listed apps](../reference/delisted.md), or the PR meets its section's condition (developer's public yes linked / what changed) | ★ | | |
| 1.4 | Scope | Flathub searched by name and id. Developer's own Flathub app → request changes unless the developer asked. Third party's → the PR names how it falls short, adds the [apps also on Flathub](../reference/flathub-overlap.md) row and a metainfo difference note; verdict NEEDS-HUMAN for a maintainer to confirm the reason | ★ | | |
| 2.1 | Provenance | Submitter account age / history / graph / other repos | ★ | | |
| 2.2 | Provenance | Source repo age, corroboration | ★ | | |
| 2.3 | Provenance | Commit identity sane (no malformed email) | ★ | | |
| 2.4 | Provenance | Timeline plausible (not account→repo→release within hours) | ★ | | |
| 2.5 | Provenance | Trust tier: established / unknown-plausible / throwaway-suspicious | ★ | | |
| 2.6 | Provenance | Tier: 1 open source / 2 closed source / 3 opaque (→reject) | ★ | | |
| 3.1 | Manifest | Source types: extra-data with sha256 + size≠0; archive only for `ayatana-stack`; file→local, no `url:`; no git | ★ | | |
| 3.1b | Manifest | `/app` holds only in-repo packaging files and the `ayatana-stack` archive; app payload, every other stack and every other dependency are `extra-data`; no vendored binaries/data in `registry/<id>/`; any other source is in the owner's [exceptions](../packagers/basics.md#remote-bytes-in-app) | ★ | | |
| 3.1c | Manifest | A support library or tool that an [existing prebuilt stack](../packagers/prebuilt.md#the-stacks) provides is pinned from that stack, not as a Debian package or second download (unless the stack lacks the part the app uses, said in a manifest comment); a new consumer is added to the stack's "Used by" | 1 | | |
| 3.1d | Manifest | `runtime-version`, `sdk`, `base-version` and SDK extension branches match [current runtimes](batch-changes.md#current-runtimes) (read the table, not memory); a payload tied to an older runtime's ABI is rebuilt upstream, not kept on the old major | ★ | | |
| 3.2 | Manifest | finish-args has no escape perms (or: declared in `dangerous_permissions` + justified → needs-human); broad perms justified; applicable narrower device overrides documented | ★ | | |
| 3.3 | Manifest | `policy:` block honest: `proprietary` accurate, `dangerous_permissions` vs actual, each reason true | ★ | | |
| 3.4 | Manifest | build-commands install-only; no patch/recompile of vendor payload (external wrapper/extra-data library/`PATH`-script adaptation OK, reviewed as code); injected code (`LD_PRELOAD` shim etc.) → reject if open-source, metainfo disclosure required if proprietary; the base app's stock `zypak-wrapper` is not injected code | ★ | | |
| 3.4b | Manifest | `packaging:` declares what the scripts do (`audit-descriptor.mjs` enforces injected-code / host-command / sandbox-off); detail text is plain and accurate in en + zh-Hans | ★ | | |
| 3.5 | Manifest | source URLs = genuine upstream (no lookalike / fork) | ★ | | |
| 3.6 | Manifest | `app-id` reverse-DNS matches real vendor (no impersonation) | ★ | | |
| 3.7 | Manifest | `update.command` is a simple relative script path | ★ | | |
| 3.7b | Manifest | Resolver picks the newest release (`releases/latest`, or list walk sorted by date/version with skips explained); pr-checks `resolver-check` green; any `stale_ignore` justified | ★ | | |
| 3.8 | Manifest | download host = official vendor domain / upstream, not submitter account | ★ | | |
| 3.9 | Manifest | Optional caps not pre-granted: offered as `catalog.optional_overrides`; any broad grant kept in `finish-args` justified in the PR | ★ | | |
| 3.10 | Manifest | PR body says honestly what was built, installed, launched and used, and what wasn't tested | ★ | | |
| 3.10a | Manifest | New listing or significant packaging change with irreversible failure consequences: relevant [failure-scenario tests](testing-playbook.md#applications-with-irreversible-failure-consequences) confirmed on the packaged build | ★ | | |
| 3.10b | Manifest | Support links: `bugtracker` is FlatPark's prefilled bug form for the app id (audit enforces); `catalog.upstream_issues`, if set, is upstream's own https tracker; `help` / `contact` don't send users to an upstream that hasn't approved the package (manual/docs OK) | ★ | | |
| 3.10c | Metainfo | Developer uses a verified upstream author or official organization name (profile Name, username only as fallback); description leads with app functionality, retains packaging disclosures, and wraps complete commands in `<code>` tags | ★ | | |
| 3.10d | Search metadata | Relevant `catalog.tags` and desktop `Keywords=`; no missing important search terms or misleading keywords | ★ | | |
| 3.10e | Category | `catalog.category` fits what the app is for; `catalog.subcategories` from [categories](../packagers/categories.md), none forced | ★ | | |
| 3.11 | Manifest | Screenshot present (one `default`), loads, shows this app; official image (any platform, promotional OK) preferred, own test-run shot in `registry/<id>/screenshots/` only when upstream has none; or its absence justified in the PR body | ★ | | |
| 4.1 | Runtime | Packaging adds no runtime fetch-and-exec of unpinned code (the unmodified app fetching its own updates/tools into its data dir = OK) | ★ | | |
| 4.2 | Runtime | `update.command` / resolve script reviewed as code (runs on CI, repo-write) | ★ | | |
| 4.3 | Runtime | Network endpoints noted; no broad filesystem×network combo | ★ | | |
| 5.1 | Artifact | extra-data sha256 == manifest pin | ★ | | |
| 5.2 | Artifact | Inspected per type (tar/zip/tgz/deb/rpm listed clean; AppImage cracked offline via `appimage-tools` `unsquashfs`, stub never run; .sh static-or-opaque); no traversal/symlink/setuid | ★ | | |
| 5.3 | Artifact | open-source app: nothing injected, no vendor file changed (upstream's setup script run unmodified per its install guide is not a change) | 1 | | |
| 5.4 | Artifact | shipped artifact == official download (re-fetch & hash); build did not alter payload | ★ | | |
| 5.5 | Artifact | bundled third-party runtimes hash-verified vs upstream where possible (unmatched → NEEDS-HUMAN) | ★ | | |
| 5.6 | Artifact | IOC scan clean (persistence/miner/reverse-shell/hardcoded-IP/embedded-ELF/RPATH injection; an upstream-built RUNPATH is noted, not an IOC) | ★ | | |
| 6.1 | Compliance | Purpose legal & policy-compliant (not piracy/malware/trademark/illegal-to-distribute) | ★ | | |
| 6.2 | Compliance | Non-FOSS is NOT a rejection reason | ★ | | |
| 6.3 | Compliance | App that can reach unlicensed content: openly published upstream, official release, PR body states the copyright risk (no copyright review of the sources) | ★ | | |
| 7.1 | Verdict | Overall: AUTO-REJECT / NEEDS-HUMAN / PASS | ★ | | |
| 7.2 | Verdict | Hard-fail triggers hit (list) | ★ | | |
| 7.3 | Verdict | PR comment drafted; reviewer recommends only, human merges | ★ | | |

Every ❌ carries verifiable evidence; the verdict follows mechanically from "any
hard-fail row hit".
