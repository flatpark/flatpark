---
description: Where the scripts CI runs and their tests live in this repository, and how to run the tests.
---

# Repository layout

## scripts/

The top level holds the commands a packager or maintainer runs by hand;
everything CI runs on its own sits in a folder by what it works on.

| Path | What it holds |
|---|---|
| `scripts/ci-container.sh` | Runs a command in the CI image on this checkout ([submitting](../packagers/submitting.md#in-the-ci-image)). |
| `scripts/publish.sh` | Builds apps into a signed local repo. |
| `scripts/check-apply-extra.sh` | Unpacks an app's pinned payload the way a system-wide install does. |
| `scripts/check-links.sh` | Checks the links and extra-data pins of some apps, or the whole catalog. |
| `scripts/read-descriptor.mjs`, `scripts/audit-descriptor.mjs` | Read and audit one `flatpark.yml`. |
| `scripts/registry/` | Lists apps and what a diff changed (`scan-registry.sh`, `changed-apps.sh`), reads pins, checks the approvals table. |
| `scripts/build/` | Builds one app, makes signing keys, installs a parent app's skeleton for an extension. |
| `scripts/publish/` | The OSTree repo and R2: export, import per arch, prune, pull and sync. |
| `scripts/catalog/` | Site data (`gen-apps-json`), the site build, discovery files, install stats. |
| `scripts/update/` | Update resolvers and pins (`check-updates.sh`, `update-pins.mjs`), stale-resolver and upstream-manifest checks, Debian pins. |
| `scripts/test-repo/` | Test repositories for PRs labeled `needs-testers`. |
| `scripts/ci/` | CI plumbing: alert issues, pruning workflow runs, the PR dead-link check. |
| `scripts/lib/` | Sourced or imported only, never run: `common.sh` and the shared `.mjs` modules. |

Comments in `registry/` that name a script keep the path it had when they were
written. Editing a manifest or resolver rebuilds and republishes the app, so
such a comment is brought up to date the next time the app changes for a real
reason.

## tests/

Tests sit under `tests/<group>/test_*.sh`, grouped like `scripts/`, plus
`tests/site/` for the site's own code. Each test sources
`tests/lib/setup.sh`, which sets `ROOT`, loads the assertions and gives
`skip_unless <command>` and `use_tmp`. Fixtures are in `tests/fixtures/`;
`tests/e2e/` holds the podman harnesses for the test repository and key
rotation, which the suite does not run.

```sh
bash tests/run-tests.sh              # everything, as many at once as there are CPUs
bash tests/run-tests.sh update       # only tests/update/
bash tests/run-tests.sh -v test_alert  # one test, with its output
```

A pull request that only changes `registry/<id>/` directories skips the suite
in `pr-checks`; any other change runs it.
