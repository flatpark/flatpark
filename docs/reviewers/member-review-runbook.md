---
description: A lightweight review of packaging quality for PRs from FlatPark members.
order: 6
---

# Member review runbook

FlatPark members trust each other. Review an internal PR to catch packaging
mistakes, missing tests and regressions before they reach users, not to
investigate the person who submitted it.

Use this only when a member PR review is explicitly requested, for example
"member review PR #N". The default [review runbook](review-runbook.md) is
unchanged. Membership does not change the [listing policies](../project/policies.md),
the security floor or who can merge ([governance](../project/governance.md)).

## For agents

Review the latest PR diff, its description and the applicable CI results.
For a new app, check the whole package; for an existing app, focus on what
changed and what it could break. Skip sections unrelated to the change.
Follow related files when needed. Trust the member's test report unless it
is incomplete or contradicted by the change.

### 1. Scope and listing

- Identify the app(s), what changed and why. Check for unrelated changes.
- For a new listing, check the official upstream release, app ID, licence,
  [de-listed apps](../reference/delisted.md) and
  [Flathub overlap](../packagers/can-it-be-packaged.md#apps-already-on-flathub)
  (search by name as well as ID). Where overlap is allowed, confirm the
  developer's request or the reason for listing, the corresponding record
  and the metainfo disclosure as applicable. A maintainer confirms the reason
  for listing alongside a third-party Flathub package.
- For a fix to a listed app, check the [incident record](../reference/incidents.md).
  For a removal or rename, check the [de-listing rules](../project/policies.md#de-listing)
  and end-of-life entry.

### 2. Packaging correctness

- Check that the release and architecture match upstream. New or changed
  downloads use the official source (or an approved build repository) and
  matching pins: `sha256` and non-zero `size` for `extra-data`.
- Check [extra-data only](../packagers/basics.md#the-one-rule-extra-data-only):
  no vendored payloads or new remote bytes in `/app` except the approved
  `ayatana-stack` archive or an owner's documented exception; local packaging
  files use local `file` sources. Prefer an
  [existing prebuilt stack](../packagers/prebuilt.md#the-stacks) over separate
  dependency pins when it supplies what is needed.
- New apps and runtime changes use the
  [current runtimes](batch-changes.md#current-runtimes), matching SDK, base and
  extensions. Check affected extensions and architectures when relevant.
- Read new or changed build commands, `apply_extra.sh`, wrappers, scripts and
  resolver logic for mistakes: wrong paths, filenames, library paths, arguments,
  permissions, architecture assumptions or stale release selection.
  `update.command` must be a simple relative script path. AppImages
  are unpacked offline; open-source payloads are not modified or injected into.
  Check any closed-source modification is allowed and disclosed. Packaging
  must not introduce unpinned fetch-and-execute behavior.
- Check new or changed metadata: ID, version, upstream developer, description,
  support links, icon, screenshots, tags and categories. The metainfo version
  must match the pinned release, the developer must be the actual upstream
  author or organization, and support links must follow FlatPark policy. New
  apps need a screenshot that shows the app or a stated reason for its
  absence. Follow
  [package basics](../packagers/basics.md#the-metainfo-and-the-version) and
  [categories](../packagers/categories.md).

### 3. Permissions and disclosures

- Check the effective `finish-args`: grant only what the app needs by default.
  Put optional grants in `catalog.optional_overrides`; check relevant
  [permission rules](../packagers/permissions.md), including the AI agent
  exception and applicable portal/device alternatives.
- Check that `policy` and `packaging` match the actual scripts and permissions:
  proprietary status, `policy.dangerous_permissions` and their reasons, packaging
  changes and reduced isolation (with English and Chinese explanations).
  A maintainer must agree to justified sandbox escapes.
  See [declaring changes](../packagers/permissions.md#declaring-changes-to-how-the-app-runs).
- For a permission or integration change, look for the test of that feature
  with the new default grants, not just a successful launch.

### 4. CI and testing

- Applicable `pr-checks` jobs must pass for the latest revision. Rely on CI for
  descriptor validation, the audit, link and resolver checks, builds and the
  unpack check where applicable. Do not repeat passing mechanical checks
  without a reason.
- For a new app or packaging change, confirm the PR records the relevant
  [testing playbook](testing-playbook.md) results: install, launch and window,
  main feature, data after restart, home-folder changes and desktop
  integration as applicable. A green build alone is not a functional test.
- If the main feature is untested, or required
  [failure-scenario tests](testing-playbook.md#applications-with-irreversible-failure-consequences)
  are missing or failing, do not recommend merging. Request a fix or testing
  (`needs-testers`) on the packaged build. For batches, follow
  [batch changes](batch-changes.md).
- Pure upstream version bumps continue through the existing automatic update
  flow; honor its testing gate when it opens a PR.

### 5. When to go deeper

Review changes to workflows, scripts, signing, repo-wide configuration and
existing resolvers for correctness and blast radius; follow governance for
approval of infrastructure or rule changes. A trusted author is not a reason
to skip this check.

No routine submitter history check, trust-tier assignment, independent
artifact re-download, bundled-runtime fingerprinting or IOC scan is needed.
Investigate further only when there is a concrete anomaly, unclear
provenance, novel packaging behavior or an exception to the rules. Use the
relevant part of the full runbook then. Do not execute unfamiliar upstream
binaries on the host; any additional app tests use the testing playbook.

### Review comment

Report only actionable findings and important testing gaps, with a file or
test reference when useful. Separate blockers from minor suggestions. No
per-check evidence table or repeat of the packager's report is needed.

- **PASS:** applicable checks pass, testing is sufficient, no blocking issue.
- **REQUEST CHANGES:** a rule violation, bug, regression or failed CI.
- **NEEDS TESTING / MAINTAINER:** required testing, approval or a policy
  decision is outstanding.

For a clean PR, a short comment is enough, for example:

> Reviewed the packaging diff, permissions and test report. CI passed.
> No blocking issues; ready for a maintainer to merge.

Re-review changed files and affected checks after a new push. An agent
recommends only; a maintainer merges.
