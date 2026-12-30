---
description: What serves flatpark.org, dl.flatpark.org and test.flatpark.org, what it costs, and the settings that have to stay as they are.
---

# Infrastructure

FlatPark runs on one Cloudflare account and GitHub Actions:

- **flatpark.org**: the site, on Cloudflare Pages, deployed by `publish.yml`.
- **dl.flatpark.org**: the signed OSTree repository, in R2 behind a custom
  domain. Runtimes come from Flathub, and an extra-data app's payload from its
  vendor, so neither is stored here.
- **hooks.flatpark.org**: the release webhook Worker
  ([`workers/release-hook`](../../workers/release-hook/src/index.js)) that
  [publish-action](../developers/publish-action.md) calls.
- **Install counts**: a Worker on `dl.flatpark.org/delta-indexes/*`
  ([`workers/install-stats`](../../workers/install-stats/src/index.js)).
- **test.flatpark.org**: one test repository per PR labeled `needs-testers`
  ([testing a PR build](../users/testing.md)), in the R2 bucket
  `flatpark-testing` behind a custom domain, signed with a separate testing
  key. Nothing in it is meant to last.

Who holds the account and how that changes is in
[governance](../project/governance.md#infrastructure); how the repository is
signed is in [security](../project/security.md#how-the-repository-is-signed).

## For agents

### Cost

R2 storage is the only cost that grows with the catalog, so packages are
shaped to keep it small:

- **Extra-data only.** Only the wrapper, metainfo and icons reach R2, a few MB
  per app; the vendor's file, and every library or tool added next to it, is
  downloaded at install time. The one shared exception is the `ayatana-stack`
  tray library, stored once for every app that uses it; anything else in
  `/app` needs the owner's approval
  ([exceptions](../packagers/basics.md#remote-bytes-in-app)).
- **Screenshots are linked** from upstream, never stored.
- **No source builds**: they store the whole compiled app,
  ten to seventy times an extra-data package.
- **One version per ref.** Publishing only adds; everything superseded leaves
  R2 on the weekly `cleanup` (Saturday 02:00 UTC, or run by hand): old
  objects, summaries, refs and de-listed apps' discovery files. The same
  workflow deletes finished GitHub Actions runs with their logs and artifacts
  (`scripts/ci/prune-actions-runs.sh` lists the ones it keeps) and, daily,
  the Actions caches no restore picks any more
  (`scripts/ci/prune-actions-caches.sh`).

R2 reads grow with users instead, and are kept off R2 by the edge cache
(see the cache rules under [Cloudflare settings](#cloudflare-settings-that-must-stay)).

To see what an app takes up, use the **Download Size** of
`flatpak remote-info flatpark <ref>`. `flatpak remote-ls` folds the extra-data
payload into its size column, so it overstates. Summing every ref still
overcounts, because OSTree shares objects (one Electron BaseApp copy serves
all Electron apps); `ostree pull --mirror` of every ref gives the live size.

### How a publish reads and writes R2

R2 is the authoritative copy of the repository. A publish starts from the
repository the previous publish cached (actions/cache), and `pull-r2.sh`
makes it match R2. Listing the bucket is what that costs, so it is skipped
when the cache is current: `sync-r2.sh` writes a random token to
`.r2-state` in R2 and in the local repository as its last step, after
setting R2's copy to `dirty` before its first upload. A cached repository
whose token equals R2's is exactly what the last complete sync left. Anything
else (a cleanup run changed R2, a sync stopped half way, the cache was not
saved) gets the full reconcile.

`pull-r2.sh` then records the repository's file list, and `sync-r2.sh`
uploads only the files that differ from it, in the same order and with the
same headers as a full sync. `FULL_PULL=1` and `FULL_SYNC=1` force the full
comparison (`REWRITE_HEADERS=1` implies the second). If the published
repository ever looks out of step with what was built, first dispatch a
publish with **full_r2_compare** checked, which sets both.

Publish never deletes from R2. Deleting is the weekly cleanup workflow's
alone: it pulls in full (`FULL_PULL=1`, never the token skip), so the file
list is all of R2, then drops dangling refs, de-lists (past their
[end-of-life retention](#end-of-life)) and prunes, re-signs,
and syncs with `RECLAIM=1`. Every file the list has and the repository no
longer does was removed by that run, and `sync-r2.sh` deletes the same key
from R2 once the new summary is live, refs before the objects they name.
That covers what publishes leave behind too (summaries
`flatpak build-update-repo` trimmed, dangling refs they dropped locally). A
key the pull did not list is never deleted, a repository without
`summary.idx` or any ref deletes nothing, and `RECLAIM=1` is refused outside
GitHub Actions.

### End of life

An app that leaves the registry is not deleted from the repository at once.
Its PR adds an entry to
[`config/end-of-life.yml`](../../config/end-of-life.yml) (the file's header
lists the fields), and `scripts/registry/check-end-of-life.sh` fails a PR that
deletes `registry/<id>/` without one, names an id that is still listed, or
rebases to an id nobody publishes.

- **Publish** runs `scripts/publish/apply-eol.sh` after importing the builds
  and before signing the summary. It re-commits every ref of each entry's id
  with `flatpak build-commit-from --end-of-life="<reason> (<de-listed page>)"`,
  signed like any commit, and leaves a ref whose commit already says that
  alone. The app ref of an entry with `rebase` also gets
  `--end-of-life-rebase=<id>=<new id>`, on each arch where the new id has a
  ref. Its `.Locale`/`.Debug`/`.Sources` refs get the notice only: the rebase
  option matches a prefix, and would point them at extensions the new app may
  not have.
- **Clients**: `flatpak update` prints the reason. For a rebase it says the
  app is end-of-life in favor of the new id, asks `Replace?` (yes with `-y`),
  installs the new id with the old one recorded as its previous id, and
  uninstalls the old one. The new app's first run renames
  `~/.var/app/<old id>` to its own and leaves a symlink behind, unless the
  new id already has a data directory. The new app ships nothing for this.
  `tests/e2e/end-of-life/run.sh` checks all of it with a real client.
- **Cleanup** keeps the refs until `EOL_RETAIN_DAYS` (200, in
  `config/flatpark.conf`) after the entry's date, so people who update rarely
  still see the notice, then deletes them like any de-listed app's. An entry
  with `retain: none` (a malicious release, a takedown) loses them at the next
  cleanup. The `.flatpakref` goes at the first cleanup either way, so nobody
  installs the app new. An invalid file stops the cleanup before it deletes
  anything.

### Install counts and stars

The Worker records one row per install or update in Analytics Engine; the
header comment in its source explains why it sits on `delta-indexes/*` and
what it stores (no IP, no raw user agent). `site-stats.yml` rolls the rows
up daily at 01:30 UTC into `dl.flatpark.org/stats/daily/*.json` and
`stats/totals.json`. Analytics Engine keeps three months, so the daily files
are the only long-term record. To recompute daily files from a given date,
run `site-stats.yml` with its `rebuild_from` input.

The same run counts each app's upstream GitHub stars into `stats/stars.json`
(`site/tools/fetch-stars.mjs`). The site reads both files on its next publish
and never calls the APIs itself, so a publish does not wait on them; the
numbers can be a day behind, and a new listing shows its stars the next day.

If counts look wrong, first check that the summary still advertises indexed
deltas: the counting depends on exactly one delta-index request per pull.

### Test repositories

`pr-test-repo.yml` keeps `pr/<N>/` in `flatpark-testing` in one of three
states, decided by `scripts/test-repo/reconcile.sh <N>` from the PR and the
bucket alone:

- **live** while PR N is open and labeled `needs-testers`: the refs of the
  apps the PR's diff touches, taken from its own pr-checks artifact
  (`flatpak-repo-<arch>-pr<N>`, kept 7 days), re-pulled into a clean repo and
  signed with the testing key. `built-from` holds the head sha it was built
  from; a push makes it stale, and the next run rebuilds it. If the
  artifacts have expired, the pr-checks run is re-run; if it is too old to
  re-run, the PR comment asks for a push or a manual re-run instead. Only a
  ready build or a retire installs flatpak in the job; waiting on a run or
  explaining why there is no build is GitHub API calls only.
- **retired** once the PR closes or loses the label: every ref gets an
  end-of-life message saying how to switch back, and a `retired` file holds
  the time.
- **purged** 14 days after that (`TEST_REPO_RETIRE_DAYS`).

The triggers only speed things up. pr-checks finishing, a label change or
close, and a dispatch each reconcile one PR; an hourly sweep plans every
prefix and labeled PR and reconciles the ones that need it, so a missed or
disabled trigger costs at most an hour. Each reconcile job handles one PR and
touches only `pr/<N>/` (`concurrency: test-repo-pr-<N>`). The workflow runs
main's code only and never checks out a PR. What it takes from the untrusted
run is checked first: the tar's paths, links and size, and which refs it
holds.

- **Environment `testing`** (deploys from `main` only) holds
  `FLATPAK_TESTING_GPG_KEY` (the armored secret testing key, no passphrase,
  fingerprint `7858FD7DD9F527EC02342A9A7630ADC35A942414`; its public half is
  [`config/flatpark-testing.pub.asc`](../../config/flatpark-testing.pub.asc)),
  `R2_ACCOUNT_ID`, and `R2_TESTING_ACCESS_KEY_ID` /
  `R2_TESTING_SECRET_ACCESS_KEY`, a token scoped to this bucket only. The
  scripts import the key into a keyring of their own; the production key is
  never in it.
- **Cache headers**: everything under `pr/` is uploaded with
  `Cache-Control: public, max-age=300`. These files are rewritten on every
  push and deleted later, so the one-year `immutable` header production
  objects get must never be used here; `scripts/publish/sync-r2.sh` is not used
  for this bucket.
- **Lifecycle rule**: R2 deletes objects under `pr/` after 120 days. It is a
  backstop for a purge that never ran, not part of the normal lifecycle.

### CI image

Every job that used to `apt-get install` or `curl | bash` a tool runs in
`ghcr.io/flatpark/ci` instead, built from
[`.github/ci-image/Dockerfile`](../../.github/ci-image/Dockerfile) by
`ci-image.yml` for amd64 and arm64. A job that installed nothing still runs on
the bare runner.

- **`:base`**: node 24, rclone, gh, ostree, and the tools resolvers call on
  the host (jq, curl, python3, file, xz, zstd, ar, 7z, bsdtar, gpg). It has no
  flatpak-builder, so `lint-and-test` skips the build tests as before.
- **`:build`**: base plus flatpak, flatpak-builder, bubblewrap, fuse3 and
  appstream. Jobs run it with `options: --privileged` for bwrap and
  rofiles-fuse. That gives a PR's build-commands no more than the bare runner
  did, since it has passwordless sudo.

Flathub runtimes are not in the image; `build-app.sh` installs what each
manifest asks for. rclone and gh are pinned by version and sha256 in the
Dockerfile. The image rebuilds when the Dockerfile changes and on the 1st of
each month for Ubuntu updates. A PR that changes it gets built but not pushed.

Inside a container job, `${{ github.workspace }}` and `${{ runner.temp }}`
expand to the host's paths, which are not mounted at that spelling. Use
`$GITHUB_WORKSPACE` and `$RUNNER_TEMP` in the shell, or write them to
`$GITHUB_ENV` in a first step, as `publish.yml` does for `OUT_DIR`.

### GitHub settings that must stay

- **The `ci` package on ghcr.io is public.** `pr-checks` pulls it for fork PRs,
  whose token can't read a private package.

- **Fork PR workflow runs need approval for all external contributors.**
  GitHub counts everyone outside the flatpark organization as external.
  Maintainers and the `triage` team are organization members, so pr-checks
  runs on their own PRs, fork or not, without approval: a team member's push
  is trusted the way their approval of someone else's push is. Every push from
  outside the organization is looked at before pr-checks runs, so a
  `needs-testers` label is enough to publish what pr-checks built.
  Maintainers approve held runs in the UI; the `triage` team (triage role on
  this repository) approves them with `/approve-ci`, which `commands.yml`
  turns into an API call. That workflow decides who may use it from the
  commenter's role on the repository, so giving someone the triage role lets
  them approve CI, and adding them to the organization lets their own PRs run
  unheld.
- **The Actions event policy for `pr-test-repo.yml`** (policy 14419) allows
  exactly `pull_request_target`, `workflow_run`, `schedule` and
  `workflow_dispatch` for that file. From 2026-12-02 GitHub disables
  `pull_request_target` on public repositories unless a policy allows it.
  Adding a trigger to `pr-test-repo.yml` means adding it to the policy too, or
  runs from that trigger are blocked. Even without `pull_request_target`, the
  hourly sweep keeps the test repositories correct.

### Cloudflare settings that must stay

- **Bot Fight Mode off** for the zone. It challenges GitHub's runners, so every
  release-hook call from an upstream's workflow gets a 403 "Just a moment…"
  page, while tests from a home connection still pass. On the free plan it is
  zone-wide and can't be scoped. If hook calls start failing that way, look up
  the Ray ID under Security → Events.
- **The one WAF rate-limit rule** guards `delta-indexes/` per IP (60 requests
  per 10 s), so the counts can't be inflated from a single address. They can
  still be from many; that is accepted.
- **Two cache rules on `dl.flatpark.org`.** Cloudflare caches no OSTree file
  by default: `.filez`, `.dirtree`, `summary.idx` are not on its extension
  list, so without these rules every pull request is an R2 read, billed per
  request past 10 M a month (it passed that in November 2026 at ~650 k a day).
  - `flatpark cache`: `/objects/`, `/deltas/`, `/summaries/`, and
    `/summary.idx`, `/summary`, `/summary.sig`, `/config`. Eligible for cache,
    edge TTL **from the origin's Cache-Control**, which `scripts/publish/sync-r2.sh`
    sets: a year for content-addressed objects, `s-maxage=60` for the mutable
    files. The free plan can't set an edge TTL under 2 h in a rule, far too
    long for `summary.idx`, so the short TTL has to come from the header.
    Browser TTL must be **Respect origin TTL**: left at the zone setting,
    Cloudflare raises a cached response's `max-age=0` to the zone's 4 h, and a
    caching proxy between a user and the edge could then hold `summary.idx`
    that long.
    After changing the headers in `sync-r2.sh`, run publish by hand with
    **rewrite_headers**, or files whose bytes don't change (`config`, old
    commits' `.commitmeta`) keep the old header.
  - `flatpark 404`: `/delta-indexes/`, edge TTL 2 h, 404 cached 2 h. The repo
    builds no static deltas, so every delta-index request is a 404. The
    install-stats Worker runs before the cache, so caching these doesn't
    affect counting.

  Check with `curl -sI` twice: `cf-cache-status: HIT` on an object and a
  delta-index, `HIT` with `age` under 60 on `summary.idx`.

### Known gaps

- `update-check` and `update-app` run the unpack check on x86_64 only;
  an aarch64 payload that doesn't unpack is caught by `pr-checks` when its pin
  changes in a PR, not on an automatic bump.
- Removing `aarch64` from an app's `build.arches` doesn't prune its arm ref.
