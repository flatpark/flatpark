---
description: What a FlatPark package is made of, what runs when, and why the app itself is never in it.
order: 2
---

# What a package is

A FlatPark package is one directory under [`registry/`](../../registry/README.md),
named exactly for the app's Flatpak id. It holds no copy of the app. Its manifest
names the vendor's own download by URL, checksum and size, and Flatpak fetches
that download on the user's machine when the app is installed. What FlatPark
builds, signs and hosts is only what goes around it: a launcher, a desktop entry,
an icon, the AppStream data and a script that unpacks the download.

## The files

| File | What it is for |
|---|---|
| `flatpark.yml` | The descriptor: name, summary, category, which manifest to build, how to check for updates, what the package changes. CI and the site read it. |
| `<id>.yml` | The Flatpak manifest: runtime, sandbox permissions, and the pinned download. |
| `apply_extra.sh` | Unpacks the download on the user's machine, at install time. |
| `<name>-wrapper` | The launcher. Sets what the app needs and starts the vendor's binary. |
| `<id>.desktop`, `<id>.metainfo.xml`, `<id>.png` or `<id>.svg` | What the desktop and software centres show. The metainfo also records the current version. |
| `resolve-update.sh` | Finds upstream's latest release and its download URL. |

Some packages carry more: a `fonts.conf`, a second launcher for a CLI, a small
shim. Each one is listed in the manifest and explained in a comment there.

## What runs when

1. **Build** (CI, on merge). `flatpak-builder` installs the launcher, the unpack
   script and the desktop files into the app. The vendor's download is not
   fetched; the manifest only records where it is.
2. **Install** (the user's machine). Flatpak downloads the vendor's file, checks
   its size and SHA-256, and runs `apply_extra.sh` offline to unpack it into
   `/app/extra`.
3. **Launch.** The desktop entry runs the wrapper, which starts the vendor's
   binary from `/app/extra`.
4. **Update.** Twice a day, and within minutes for apps whose upstream sends us
   a release notice, `resolve-update.sh` is asked for the latest version. When
   it changed, CI re-pins the download, adds a release to the metainfo and
   publishes. The user's next `flatpak update` downloads the new file and runs
   `apply_extra.sh` again.

## The one rule: extra-data only

The app always comes from the vendor's own URL, fetched at install time (Flatpak
calls this *extra-data*). FlatPark doesn't build apps from source and doesn't
host their files. Three reasons:

- **You run what the vendor shipped.** A reviewer checks a pin and an unpack
  script, not a build. Users can compare the checksum with the vendor's.
- **Closed-source apps can be listed.** Most licences allow downloading from the
  vendor but not redistributing; we never redistribute.
- **It stays cheap and fast.** A package on FlatPark's storage is a few
  megabytes of scaffolding instead of the whole app, and an update is a re-pin,
  not a rebuild, so it ships minutes after upstream's release. CI downloads the
  new file once to record its checksum and size; users download it from the
  vendor, never from FlatPark.

The one thing a package may build in is a shared support library from
[`flatpark/prebuilt`](prebuilt.md). Everything else
the app needs and the runtime lacks is a second extra-data download.

## For agents

### `flatpark.yml`

```yaml
id: com.example.App           # required: the directory name
name: Example App             # required
summary: One-line description # required
website: https://example.com/
source_url: https://github.com/example/app   # upstream source; or the build repository; closed: the vendor's download page
developer:                    # who publishes the app (see below)
  type: person                # person | organization | company
  github: example             # person/organization: GitHub username; required
  url: https://example.com/   # company: official site; required there, optional otherwise
  name: Example Studio        # optional: overrides the metainfo developer name
build:
  manifest: com.example.App.yml  # required, relative to this directory
  branch: stable              # default: stable
  mode: extra-data
  arches: [x86_64, aarch64]   # default: [x86_64]
catalog:
  category: Office
  subcategories: [documents] # optional, slugs from categories.md
  tags: [Example, Demo]
  source_public: true         # only when the licence isn't open source; cite evidence
  upstream_approved: true     # only with a row in upstream-approvals.md
  stars_repo: owner/name      # only when source_url is not upstream's repo; or none
  interface: cli              # gui (default) | cli | web; required for Terminal=true
  upstream_issues: https://github.com/example/app/issues  # only when upstream takes reports directly
requires:                     # other Flatpak apps it runs with, if any
  - remote: flathub
    ref: org.winehq.Wine//stable-26.08
    name: Wine
update:
  command: ./resolve-update.sh
  stale_ignore: 'Nightly'     # only if newer upstream releases are skipped on purpose
  review: "bundles Debian libraries an update can outgrow"  # only if every update waits for a tester
  major_review: false         # only if the version's first number moves on every release
policy:
  proprietary: true           # packaging policy flag
  dangerous_permissions: []   # high-risk finish-args, each with a reason (permissions.md)
packaging:                    # anything beyond a plain launch
  - kind: seeded-config
    detail:
      en: "One sentence a user can read."
      zh-Hans: "同一句话的中文。"
```

- `build.arches`: list `aarch64` only when upstream publishes an arm build and
  the manifest pins it. Each extra-data source then carries its own
  `only-arches`. The simplest shape gives both payloads the same `filename`, so
  `apply_extra.sh` unpacks one name on either arch.
- `catalog.category` picks the app's section on the site. Use a freedesktop
  main category (`AudioVideo`, `Development`, `Education`, `Game`, `Graphics`,
  `Network`, `Office`, `Science`, `System`, `Utility`), `Finance`, `Security`, or
  one of FlatPark's own: `AI` for AI clients, agents and local model runners,
  `Communication` for messengers, team chat, meetings and mail. `Network` is
  browsers, downloads and file transfer; an SSH client is `System`. The
  audit rejects anything the site has no section for; the full list is the
  map in `scripts/lib/catalog-sections.mjs`. Flathub's "Productivity" is its label
  for `Office`. Whether an app is a
  command-line tool isn't a category: its category stays what the tool is for.
- `catalog.source_public` says the application's source code is public. The
  app page and search label every app with one of three tiers, each with a
  hover tooltip:
  - **Open Source**: every licence in `project_license` is open source. This
    comes from the licence alone and needs no field.
  - **Source Available** (源码公开): the licence is not open source (custom,
    non-commercial, Commons Clause and the like), but `source_public: true`
    says the source is public.
  - **Proprietary**: the licence is not open source and the source is not
    public.

  Set `source_public: true` only after checking the source and terms of the
  release FlatPark packages, and put a link to that evidence in a comment on
  the same line; the audit fails without one. A release-only or packaging
  repository does not show that the application source is public. When an
  upstream licence becomes open source, fix `project_license` and
  `policy.proprietary` instead. When in doubt whether a licence is open
  source (a custom licence, or one with extra conditions), treat it as not
  open source: Source Available is safer than a wrong Open Source label. An app whose licence is unknown and that has
  no proprietary marker gets no label.
- `catalog.subcategories` files the app under the finer filters inside a
  section, such as Development › Database clients or AI › Coding agents. Pick
  from the fixed list in [categories](categories.md), which gives examples of
  apps already filed under each one. A subcategory that belongs to another
  section lists the app there too. Leave it out when none fits.
- `catalog.tags` helps users find the app in the site's search. Include relevant
  core features, common abbreviations, supported formats (e.g. GGUF, DOCX),
  integrations and recognizable aliases. Use terms users would actually search
  for, not unrelated keywords or exhaustive lists.
  The desktop launcher has its own search metadata: `.desktop` `Keywords=`
  is a semicolon-separated list (with a trailing semicolon). Keep useful
  upstream keywords and localized entries; add terms where they help users find
  the app. The site search matches them too, together with the metainfo's
  `<keywords>`, and ranks them a step below `catalog.tags`. It reads only the
  files in the registry directory, and only the untranslated entries plus the
  site's languages. Neither desktop nor AppStream keywords replace `catalog.tags`.
  When changing search metadata, check representative queries in the site or
  desktop launcher (e.g. `Gio.DesktopAppInfo.search()` on GLib), and run
  `desktop-file-validate` on any edited desktop files.
- `catalog.interface` says how the app is used: `gui` (the default, leave it
  out), `cli` for a command-line tool, `web` for a local server used through
  the page it serves in a browser (llama.cpp). It is required when the
  `.desktop` has `Terminal=true`, which looks the same for `cli` and `web`. The
  site shows a `CLI` or `Web UI` chip. Packaging either, file access included, is in
  [command-line tools and web UIs](solutions/command-line-tools.md).
- `catalog.upstream_approved` is the blue shield. CI fails it without a matching
  row in [upstream approvals](../reference/upstream-approvals.md).
- `catalog.upstream_issues` is upstream's own issue tracker as an `https` URL,
  for an app whose upstream takes bug reports directly. The app page shows it
  as an "Upstream issues" row next to Source. The metainfo `bugtracker` still
  points at FlatPark's prefilled bug form, so reports come to FlatPark first
  and this link is shown in addition. It may not point at FlatPark's own
  tracker.
- `catalog.stars_repo` says which GitHub repository's stars the site shows
  and sorts by. Leave it out when `source_url` is upstream's own repository;
  that one is used. Set it to upstream's `owner/name` when `source_url` is a
  [build repository](#build-repositories), and to `none` for a closed app whose
  `source_url` is the contributor's own packaging repository (a `-flatpak`
  repo). When the developer publishes releases from a repository of
  their own, name it here so the audit knows it is meant. Extensions never show
  stars. Stars are counted once a day, so a new listing or a changed
  `stars_repo` shows on the site the day after. The PR audit warns about a `source_url` that looks like a build or
  packaging repository and has no `stars_repo`.
- `developer` says who publishes the app on the site. It is a separate identity
  from the app id and the metainfo `<developer id>`, which are left exactly as
  upstream ships them. `type: person` is an individual developer, `type:
  organization` is a GitHub organization or team, and both require `github`, the
  GitHub username the site groups by. Do not attach an organization's apps to
  one member's personal account: use the organization's own GitHub username.
  `type: company` is a vendor without a GitHub identity and requires `url`, its
  official https website; the site links there and groups by the site's host
  name (with `www.` dropped). `url` is optional for people and organizations;
  when present it replaces the GitHub profile as the external link. Apps with
  the same GitHub username (case-insensitive) or the same company host name
  belong to the same developer. Every developer gets a page at
  `/developers/<slug>/` listing their apps: the developer name under an app's
  title opens it, and the app's details show the external link as "Developer
  site" ("Company site" for a company). A developer with more than one
  distinct app is also listed at `/developers/` (Developers on the home page),
  ranked by the combined 30-day installs of their apps or by app count.
  Extensions do not count, and builds of one app count once: names that match
  once the parenthesized flavour and a channel or edition word (Nightly, CN,
  GUI…) are dropped, or the same `source_url` with one name extending the
  other. `name` is optional and overrides the `<developer><name>` shown on the
  site.
- `source_url` is where the app comes from: upstream's source if it is open, the
  [build repository](#build-repositories) if one makes the release, the
  contributor's packaging repository if the package came from one. A closed app
  without any of these points at the vendor's download page. Never an unrelated
  packaging repository, such as a Flathub manifest the package was once modelled
  on.
- `requires` lists other Flatpak apps the app runs with. Flatpak has no
  dependency between apps, so the site's install command installs them too,
  and the app page says they are needed; a `.flatpakref` can't bring them.
  The app itself must tell a user who started it without one what to install.
- `packaging` declares what the package changes around the vendor's build;
  the kinds and levels are in [permissions](permissions.md#declaring-changes-to-how-the-app-runs).

### App detail metadata

Use these optional keys under `catalog` when the package has verified setup
requirements, a local browser UI, optional permissions, limitations, tracked
bugs, recorded test results or a known upstream position. Setup steps and
optional changes live here and nowhere else: the metainfo only introduces the
app ([the metainfo](#the-metainfo-and-the-version)), and the app page shows
these as its notes.

```yaml
catalog:
  host_setup:
    - en: Install FUSE 3 on the host.
      zh-Hans: 请在宿主机上安装 FUSE 3。
  web_ui:
    url: http://127.0.0.1:8080
    launch:
      en: Start the app and then open this address in your browser.
      zh-Hans: 启动应用后，在浏览器中打开此地址。
  optional_overrides:
    - id: downloads-access
      title:
        en: Read your downloads
        zh-Hans: 读取下载文件夹
      detail:
        en: Lets the app open files from your downloads folder.
        zh-Hans: 允许应用打开下载文件夹里的文件。
      args: ["--filesystem=xdg-download:ro"]
    - id: limit-home
      title:
        en: Only your project folders
        zh-Hans: 只开放项目文件夹
      detail:
        en: Replaces access to your whole home folder with the folders you choose.
        zh-Hans: 收回整个主目录的权限，只开放你选的文件夹。
      args: ["--nofilesystem=home"]
      input: folders
  known_limitations:
    - en: Launch at login is unavailable.
      zh-Hans: 无法在登录时自动启动。
  upstream_stance:
    stance: neutral
    url: https://github.com/example/app/issues/123
  flathub_overlap:              # only when Flathub carries the app too
    flathub_id: org.example.App # only when Flathub's id differs
    dedupe_recommend: hide-flathub
    reason:
      en: Flathub's package is a third party's and has fallen far behind.
  tested:
    version: "1.4.2"
    date: 2026-12-30
    on: [Fedora 43 GNOME, Arch Linux KDE Plasma]
    results:
      - feature: {en: Sign-in, zh-Hans: 登录}
        result: works
      - feature: {en: Tray icon, zh-Hans: 托盘图标}
        result: partial
        note:
          en: The menu opens only on left click.
          zh-Hans: 菜单只能左键打开。
```

- `host_setup` lists steps that are necessary on the host for the app or a
  named feature to work. Name the feature when the requirement only applies to
  it. A step on other apps belongs here too, such as the override each browser
  needs to reach the app; optional changes to this app are `optional_overrides`.
- `web_ui.url` is the package's default browser address, including any port
  and path, using HTTP(S) on `localhost`, `127.0.0.1` or `[::1]`.
  Use it for GUI apps with a browser interface too. The optional `launch`
  note should explain whether the launcher opens the browser or the user
  needs to open it and describe any prerequisites such as loading a model.
- `optional_overrides` lists the changes a user may make to the app's
  sandbox: narrowing a default grant, turning on what was left out, trying
  without a [workaround variable](#workaround-variables-are-explained-in-an-override).
  Each entry has a stable, unique lowercase kebab-case `id`, a short localized
  `title`, a localized `detail` saying what it does and what it costs, and an
  `args` list of literal Flatpak context options in `--option=value` form, one
  argv element per item. Omit scope flags, the app ID and reset commands: the
  site builds the command that turns the entry on and the one that restores
  the default from `args`.
  - Where the user picks the folders, as when narrowing home to their
    projects, set `input: folders`; `args` may then be left out. The site
    shows a placeholder to replace and Parkland a folder picker; each folder
    adds a `--filesystem=<folder>` after `args`. No other paths that users
    would have to replace.
  - An entry whose `args` only take grants away (`--nofilesystem`,
    `--nodevice`, `--unshare`…) is shown as narrowing access, and restoring
    it gives back only what it took. Any other entry is shown as turning
    something on, with the caution and warning permissions it grants.
  - Shared components bring their own entries, which no package writes: an
    app that mounts `org.flatpark.Mise` gets `mise-off`, and one built with
    the shared SDK extension launcher gets `sdk-extensions`
    (`scripts/lib/component-overrides.mjs`). Their IDs are reserved.

  The public `/catalog.json` exposes these entries, the components' included
  (with `source` naming the component), as `apps[].optional_overrides` for
  Parkland, with an additional `permissions` array derived from the same
  caution and warning classifications as default grants, and `restore_env`
  holding the package's own value of any variable an entry sets. Entries in that array carry English
  labels and localization keys, and mark writable filesystem access explicitly.
  Before applying an override, show its purpose, exact arguments and permission
  disclosures, then ask for consent. Apply it only to an installation with
  the matching app ID and FlatPark origin. When turning a toggle off, restore
  any previous settings and leave unrelated overrides in place.
- `known_limitations` lists features unavailable or curtailed in the package.
- `upstream_stance` records what upstream has said about this package or about
  Flatpak: `welcomed` (they know the package and are happy with it),
  `neutral` (no position taken, or no reply), `unsupported` (they do not help
  with Flatpak builds) or `declined` (they have said they will not support
  Flatpak). Link `url` to where they said it, an https issue, discussion or
  post. The optional localized `note` replaces the app page's stock sentence
  for the stance. Upstream approval of the listing stays `upstream_approved`.
- `flathub_overlap` records that Flathub carries the app too, for every app
  with a row in [apps also on Flathub](../reference/flathub-overlap.md). Give
  `flathub_id` only when Flathub's app id differs from ours. `reason` is the
  localized why, the same as the row's. A reason that pins a version, a
  runtime or anything else that changes with time says as of when ("As of
  2026-12-31, Flathub's is on the 25.08 runtime"), so a stale claim is easy
  to spot. `dedupe_recommend` is what we suggest to a store that shows both
  remotes: `hide-flathub` (ours is the one to pick), `hide-flatpark`
  (Flathub's is) or `keep-both` (they are meant to sit side by side, or
  either works). The app page shows a "vs Flathub" chip
  and row with both, and the site publishes every entry as
  `/flathub-overlap.json` (`id`, `flathub_id`, the English `reason`,
  `dedupe_recommend`).
- `tested` records a hand test of the package: the quoted upstream `version`
  tested, the `date` (`YYYY-MM-DD`), the systems it ran `on`, and `results`,
  each a localized `feature` with `result` `works`, `partial` or `broken` and
  an optional localized `note`. List what a user would try: sign-in, the main
  task, files, audio and video, notifications, tray. Update it when you test
  a new version, and keep failures here even when they are also known
  limitations. Without `tested` the app page greys out the "What works" row
  as not added yet, with a link for users to tell us how the app works.
- `known_bugs` lists unique positive issue numbers from the FlatPark tracker.
  Confirm each report applies to this package and remove references when the
  package fix is available. The site reads titles and states from GitHub during
  the build. Temporary lookup failures retain the tracker link. GitHub
  responses that identify a pull request or a missing issue omit the entry.

Localized text is plain text keyed by locale, with English (`en`) required
and Simplified Chinese (`zh-Hans`) encouraged. The app page falls back to
English. Omit unused keys. The descriptor audit uses the site's YAML parser
for these fields. Install site dependencies with `npm ci --prefix site`
before auditing descriptors that use them.

### The manifest

A typical manifest, trimmed (the full file is
[`dev.tabularis.Tabularis`](../../registry/dev.tabularis.Tabularis/dev.tabularis.Tabularis.yml),
a Tauri app whose upstream approved the listing and pushes its releases to us):

```yaml
id: dev.tabularis.Tabularis
runtime: org.gnome.Platform
runtime-version: "51"
sdk: org.gnome.Sdk
command: tabularis
separate-locales: false
build-options:
  no-debuginfo: true
finish-args:
  # why each grant is needed, one comment per group
  - --share=ipc
  - --share=network
  - --socket=wayland
  - --socket=fallback-x11
  - --device=dri
  - --talk-name=org.freedesktop.secrets
modules:
  - name: tabularis
    buildsystem: simple
    build-commands:
      - install -Dm755 apply_extra.sh /app/bin/apply_extra
      - install -Dm755 tabularis-wrapper /app/bin/tabularis
      - install -Dm644 dev.tabularis.Tabularis.desktop /app/share/applications/dev.tabularis.Tabularis.desktop
      - install -Dm644 dev.tabularis.Tabularis.metainfo.xml /app/share/metainfo/dev.tabularis.Tabularis.metainfo.xml
      - install -Dm644 dev.tabularis.Tabularis.png /app/share/icons/hicolor/512x512/apps/dev.tabularis.Tabularis.png
    sources:
      # BEGIN MANAGED EXTRA-DATA
      - type: extra-data
        filename: tabularis.deb
        only-arches: [x86_64]
        url: https://github.com/TabularisDB/tabularis/releases/download/v0.28.0/tabularis_0.28.0_amd64.deb
        sha256: 237649b0…
        size: 20561470
      # END MANAGED EXTRA-DATA
      - type: file
        path: apply_extra.sh
      - type: file
        path: tabularis-wrapper
      # … one `type: file` per packaging file
```

- **Runtime.** Use the current major of the app's runtime:
  `org.freedesktop.Platform` / `org.freedesktop.Sdk` 26.08,
  `org.gnome.Platform` / `org.gnome.Sdk` 51, or
  `org.kde.Platform` / `org.kde.Sdk` 6.12. Never an older major for one app.
  Which one to pick depends on what the payload brings with it; see
  [choosing a format](formats/README.md).
- **`apply_extra` must be installed to `/app/bin/apply_extra`.** That path is
  how Flatpak finds it.
- **The managed block** (`# BEGIN MANAGED EXTRA-DATA` … `# END`) is rewritten
  whole by the updater. Anything else inside it is lost on the next update, so
  a fixed second download (a prebuilt tool, a fonts archive) goes *outside* the
  block. Debian packages pinned as extra-data have their own block,
  `# BEGIN MANAGED DEBIAN <suite> <components>`, re-pinned by a separate job.
  A second download that has releases of its own goes *inside* the block,
  resolved by the app's resolver; see [bundled downloads](#bundled-downloads).
- **`size` must be right.** Flatpak checks it before the checksum. When you
  change a URL by hand, change `sha256` and `size` together; a wrong size
  builds fine and fails only at install ("Wrong size for extra data").
- **`no-debuginfo: true` alone does not strip.** It drops the debug split; if
  `/app` contains real binaries (not just scripts), add `strip: true` as well,
  or the ref grows instead of shrinking.
- **`finish-args`** are the smallest set that lets the core feature work, with
  a comment on each group. Optional extras are offered as
  [`catalog.optional_overrides`](#app-detail-metadata), not granted; see
  [permissions](permissions.md).

### `apply_extra.sh`

This is the part that differs most from an ordinary Flatpak, and the part that
breaks installs when it is wrong. It runs:

- **at install and on every update,** on the user's machine, in `/app/extra`,
  where Flatpak has put each download under its `filename`;
- **offline** — no network at all;
- **inside the runtime, with only the runtime's `/usr` and `/app/extra`
  visible** on a system-wide install. `/app/bin` is not there, so a tool the
  script needs (unsquashfs for an AppImage, for example) has to arrive as
  extra-data too, not be built into the app;
- **as root with every capability dropped** on a system-wide install. A `tar`
  or `bsdtar` that tries to restore the archive's owner fails and aborts the
  unpack. Always pass `--no-same-owner`. A `--user` install runs as the user and
  never shows this, which is why the check below exists. Archives made without
  `fakeroot` record a real uid (1000, 1001…);
  `bsdtar --numeric-owner -tvf <file> | awk '{print $3":"$4}' | sort -u` shows it.

What it must do:

- Check each expected download exists, unpack it, and move the app to a fixed
  path (`/app/extra/<name>`), not a versioned one, so the wrapper works across
  updates.
- Don't hardcode a name upstream can change between releases: a versioned
  directory, or the launcher binary itself. Updates are merged without a
  human, so read the name out of the archive (a `.deb`'s own desktop entry
  `Exec=` is the authority for Electron builds) and fail if it is ambiguous.
- Check the binary it is about to hand to the wrapper exists, and fail with a
  clear message if not. An upstream that changes its archive layout then fails
  the update check instead of shipping a broken app.
- Delete the downloaded archives and staging directories. What is left in
  `/app/extra` stays on the user's disk.
- Nothing that must be *exported* — the desktop entry, icon, metainfo — can come
  from here. Flatpak exports files at build time, before the download exists.
  Ship them as `type: file` sources even if the vendor's archive has its own.

The runtime has `bsdtar` (libarchive: tar in every compression, zip, `.deb`,
`.rpm`, 7z), GNU `tar` and the usual coreutils. It has no `ar`, `dpkg`, `rpm2cpio`
or `unsquashfs`.

Test it the way a system install runs it before opening a PR:

```sh
./scripts/check-apply-extra.sh com.example.App
```

It runs the real pinned download through your `apply_extra.sh` as root without
capabilities, offline. The update job runs the same check on every new upstream
release and holds back a pin that fails it.

### Icon

Name it `<id>.png` or `<id>.svg` in the package directory, even if the manifest
installs it under another name: the site only picks up that name, and
`audit-descriptor.mjs` fails without it. A PNG is at most 512×512 (Flatpak's
validator rejects larger); resize with `ffmpeg` or `rsvg-convert` from the SDK.

### The wrapper

A short `sh` script installed as `/app/bin/<command>`. It passes the flags the
app needs in the sandbox, sets the few variables the manifest can't, then
`exec`s the vendor's binary from `/app/extra`. Keep it to that: anything that
writes files, patches the payload or preloads code changes the packaging level
and must be declared. Say why each line is there in a comment; the next
packager reads the wrapper first.

#### Environment variables go in the manifest

Set a variable with a fixed value in `finish-args` as `--env=NAME=value`, with
a comment saying why, not as an `export` in the wrapper:

- **The user can change it.** `flatpak override --env=NAME=…` and `flatpak run
  --env=NAME=…` win over `finish-args`. An `export` in the wrapper runs after
  both and overwrites them, so a user can't turn a workaround off.
- **It can be seen.** `flatpak info --show-permissions` and override editors
  such as Flatseal list it; nobody has to read a script.

A value from `finish-args` also replaces the host's: a `QT_QPA_PLATFORM=wayland`
set for the whole session doesn't reach an app pinned to `xcb`, which is usually
what the pin is for.

`audit-descriptor.mjs` fails a launcher script that exports a fixed value at
its top level. Only what `finish-args` can't express stays in the wrapper, with
a comment saying why it isn't in the manifest:

- a value built from another variable: `TMPDIR="$XDG_RUNTIME_DIR/app/$FLATPAK_ID"`,
  `HF_HOME="$XDG_DATA_HOME/huggingface"`;
- a path added to an existing list: `LD_LIBRARY_PATH`, `PATH`;
- a choice made at launch, such as Wayland or X11 by `WAYLAND_DISPLAY`;
- `unset` of a variable that leaks in from the host (`ELECTRON_RUN_AS_NODE`).

#### Workaround variables are explained in an override

A variable that works around a bug (a renderer, a display backend, a locale) is
right for the app and driver versions it was tested with. When either changes,
it can stop being needed or start doing harm.

- Grep the app's startup code for the variable first. An app that sets it
  itself needs nothing from the package.
- When the package sets one, an [`optional_overrides`](#app-detail-metadata)
  entry says what it does and what removing it costs, and tries without it. A
  variable left out on purpose, for hardware where it helps, gets the same:
  the symptom, and an entry that sets it.

```yaml
catalog:
  optional_overrides:
    - id: gpu-rendering
      title:
        en: Try GPU rendering
      detail:
        en: >-
          This package sets WEBKIT_DISABLE_DMABUF_RENDERER=1, which avoids a
          blank window on some GPUs but renders more slowly. This turns GPU
          rendering back on.
      args: ["--env=WEBKIT_DISABLE_DMABUF_RENDERER=0"]
```

Restoring the default sets the package's value again; the site takes it from
`finish-args`. `--unset-env=NAME` would not: it removes the variable from the
app's environment altogether.

Variables that are part of how the package works (`TMPDIR`, a data directory)
need the manifest comment only; one gets an entry only when a user might want
it changed, such as an update check turned off.

### The metainfo and the version

Flatpak has no version field for extra-data. **The version lives in the
metainfo**, as the newest `<release version="…" date="…">` entry, and that is
what the updater compares against. A new package starts with one `<release>`
for the version it pins.

The description is the app's introduction, on the site and in GNOME Software
and KDE Discover: what the app is and does, and the community-package line.
Everything about using the package lives in `flatpark.yml`: setup steps,
[optional overrides](#app-detail-metadata) and
[workaround variables](#workaround-variables-are-explained-in-an-override)
are catalog details, sandbox permissions and their reasons come from the
manifest and `policy.dangerous_permissions`, and the description repeats none
of them.

The rest of the metainfo:

- **Developer is required.** In `<developer><name>…</name></developer>`,
  use the actual upstream author or organization. Prefer the author name in
  the upstream project's metadata or README, or the GitHub profile's **Name**
  field (not its username), or the equivalent on another forge. For example,
  use Etienne Lescot for OpenScreen, not `getopenscreen`. For an app developed
  by an organization, use its official display name consistently across its
  apps; prefer an explicitly credited author over a mere publishing namespace.
  Use the account username only when no meaningful name is available on the
  upstream forge; never guess or infer a name from the username.
  Verify the actual app repository and follow repository redirects. Where
  `source_url` points at an independent build or mirror, check the upstream
  repository instead (often recorded as `catalog.stars_repo`). For an app
  with no public repository or owner account, use the vendor or named author(s).
  Never leave it empty, name the packager in place of upstream, or use generic
  labels such as "Community package", "contributors", or "developers".
  An independently developed installer or fork is credited to its own
  upstream author; proprietary extension payloads are credited to the vendor,
  not the extension's packaging repo. Keep community-packaging disclosures
  in the description, not in the developer field.
- **Introduce the app, nothing else.** Start with a concise sentence
  explaining the app's main purpose: a first paragraph of up to 200
  characters is the lead of "About this app". Then what it does (a short list
  works well), and close with the community-package line. Leave out the
  sandbox permissions, `flatpak override` commands for this app, mise and SDK
  extension notes and host setup: each has its place in `flatpark.yml` (see
  above). A description taller than about ten lines is folded on the page; aim
  for under about 800 characters.
- **Say it is a community package**, in one closing sentence: it repackages the official upstream build
  unmodified. A closed-source package that injects code says what it injects
  instead of "unmodified". A package from a [build repository](#build-repositories)
  names that repository and points its support links there.
- **Add the app's name in other languages** when upstream uses it, as a
  translated `<name>`, such as `<name xml:lang="zh_CN">企业微信</name>` next to
  `<name>WeCom</name>`. The site shows it on pages in that language, puts it
  next to the untagged name in page titles, and matches it in search. GNOME
  Software and KDE Discover show it to users of that language. Only the name
  is used this way: the description stays in the untagged language. Which
  `xml:lang` tags count for which site language is listed in
  `site/src/i18n/config.mjs` (`appstream`).
- **Wrap commands in `<code>` tags.** Put each complete command, including its
  arguments, in its own tag, with surrounding prose and punctuation outside,
  such as how a command-line tool is run (`flatpak run --command=<name> <id>`).
- **Support links** go where someone knows about the package. `help` is the
  site's Support row. The metainfo `bugtracker` is not only for our site:
  GNOME Software and KDE Discover show it as their "Report an issue" button.
  - Every package, closed-source or open, approved or not, from upstream or
    from a [build repository](#build-repositories), points `bugtracker` at
    FlatPark's bug form with the app id filled in, the same link as the site's
    "Report an issue" button:
    `https://github.com/flatpark/flatpark/issues/new?template=1-bug.yml&title=%5BBug%5D+<id>%3A+&app=<id>`
    (built with `URLSearchParams`; in the XML `&` is written `&amp;`, e.g.
    `...issues/new?template=1-bug.yml&amp;title=%5BBug%5D+com.example.App%3A+&amp;app=com.example.App`).
    Every report lands in FlatPark's tracker first, where we triage it:
    packaging problems are ours to fix, and a bug that turns out to be the
    app's is passed on to upstream with what we found (`report-to-upstream`).
    Upstream never asked for an unapproved package, and a vendor didn't make
    a community one, so a sandbox problem reported there goes nowhere and
    costs them time.
  - `catalog.upstream_issues: <https URL>` adds an "Upstream issues" row on
    the app page next to Source, for an app whose upstream needs to take
    reports directly. The metainfo `bugtracker` stays FlatPark's form either
    way.
  - For `help`, a closed-source package uses FlatPark's tracker too. An
    open-source one may keep upstream's user manual or docs, since reading
    them bothers no one. A page that asks upstream for support (a forum,
    GitHub Discussions, a support or contact page) does not stay: point `help`
    at FlatPark's tracker instead, and drop `contact` links to upstream's
    chat.

  `homepage` and `vcs-browser` stay upstream's. The audit fails a
  `bugtracker` that is missing or is not exactly the prefilled link for the
  app id, and a `catalog.upstream_issues` that is not an `https` URL or points
  at FlatPark's own tracker.
- **`project_license`** is the app's real licence; for closed source,
  `LicenseRef-proprietary=<URL of the vendor's terms>`.
- **Telemetry** is upstream's feature: someone installing the app already
  trusts upstream or needs what it does. If you happen to notice telemetry or
  analytics while packaging or testing, you can mention it in the description
  (and how to turn it off, if there's a setting). Don't go looking for it;
  it's not a check, and saying nothing means only that nobody noticed.
- **Screenshots** are expected: an app page without one is the first thing a
  visitor notices. Each is an `<image>` URL, never a file in the package; the
  site downloads it at build time and serves it as WebP, falling back to the
  URL if the download fails. Exactly one `<screenshot type="default">`, each
  with a short `<caption>`.
  - **Official images first.** Look on the official website (product,
    download and feature pages, the docs), the README of the upstream
    repository and upstream's store listings before taking one yourself.
    Link the image where upstream hosts it; `github.com/user-attachments/…`
    URLs from a README are fine.
  - **What fits:** any official image that shows this app: a screenshot from
    another platform (Windows, macOS) and upstream's promotional images
    (a composite, a feature banner, a window on a styled background) are all
    fine. Prefer the desktop client over mobile or web when upstream has
    both, and the most current one when several versions are shown. Leave
    out only what is not this app: another product of the same vendor, or a
    third party's image.
  - **Nothing official at all:** use the screenshot from your own test run
    ([testing playbook](../reviewers/testing-playbook.md#it-starts-and-draws)),
    taken of the app doing something real, with no account, personal data or
    host desktop in it: crop away panels, docks and other windows. Commit it
    as `registry/<id>/screenshots/<name>.png` (not in the manifest's sources)
    and link it on `main`, with a comment saying where it came from:

    ```xml
    <!-- Upstream publishes no screenshot; taken from a test run of 1.2.0. -->
    <image>https://raw.githubusercontent.com/flatpark/flatpark/main/registry/<id>/screenshots/editor.png</image>
    ```

    The URL answers only once the PR merges. Until then the site build reads
    the file from the checkout and the link check confirms it exists, so the
    PR preview and checks work as with any other screenshot.
  - **An app whose window is an overlay** (a screenshot or colour-picker tool
    that grabs the whole screen): it holds the keyboard while open, and its
    own capture can't take itself. Start a capture from
    outside with a delay, e.g. `(sleep 20; grim shot.png) &` on wlroots or
    Hyprland, then bring the overlay up. Annotate a public image (the app's
    README, say) rather than your own desktop, and crop the rest.
  - **No screenshot** only when the package has no window of its own (a
    browser-signing helper, an extension of another app) or the app can't be
    run far enough to show one. Say which in the PR.

### `resolve-update.sh`

Prints the latest release as JSON on stdout (logs go to stderr), and nothing
else. It does no hashing and touches no file:

```json
{
  "version": "1.2.3",
  "releaseDate": "2026-06-19",
  "sources": [
    { "filename": "app.tar.gz", "url": "https://example.com/app-1.2.3-linux-x86_64.tar.gz" }
  ]
}
```

- `filename` must match the one in the manifest and be a plain filename
  without directory components.
- Use a public `https://` URL without credentials. When the pin updater
  downloads the file, every redirect must also go to a public HTTPS URL.
- `releaseDate` is upstream's release date. If upstream doesn't publish one,
  leave it out and the release is dated the day the update is picked up. A
  `<release>` with no date is ignored by Flatpak, which then shows no version
  for the app.
- For several arches, emit one source per arch with `"arch": "x86_64"` or
  `"arch": "aarch64"`.
- If upstream re-uploads a fixed build under a new name (`1.2.3-2`), put the
  revision in `version`; otherwise the version compares equal and the new file
  is never pinned.
- Optional: `size` and/or `sha256` per source (re-pin when upstream silently
  replaces the file behind the same URL; a re-cut can keep the same byte count,
  so prefer `sha256` when upstream publishes one), `releaseUrl` and
  `releaseNotes` for the metainfo. With both `sha256` and `size` the pin is
  taken without a download.
- GitHub release asset URLs need none of that: update-pins reads the asset's
  `digest` and `size` from the releases API, which both catches an in-place
  re-upload and pins a new version without downloading it.
- A vendor that serves one unversioned URL (`app_amd64.deb`) often has an
  electron-updater feed beside it (`latest-linux.yml`) with `version` and
  `releaseDate`: read the version there and return the fixed URL
  ([UpNote](../../registry/com.getupnote.UpNote/resolve-update.sh)). Until the
  next re-pin after an upstream re-cut, the recorded sha256 no longer matches,
  so the pin refresh is what keeps such an app installable.
- Match the asset name tightly (anchor it, include the arch and extension). A
  loose pattern picks whichever variant sorts first when upstream adds one.
- A tight match has a failure mode of its own: when upstream renames the
  asset or the tag prefix, a resolver that walks the release list for the
  newest match quietly settles on the release already pinned, and the app
  stops updating without anything failing. Prefer `releases/latest` and let a
  missing asset fail. Walk the list only when upstream really does publish
  releases without a Linux build (Windows first, Linux a day later; one repo
  for several products), and say in a comment which releases you skip and
  why.
- When you walk the list, choose by `published_at` or by version, never by
  list position. The API orders by tag creation, so a re-cut (`2026.11-r3`)
  whose tag was created before its predecessor was published lists after it.
- The sweep checks every GitHub-hosted resolver's pick against upstream, and
  pr-checks (`resolver-check`) does the same for each resolver a PR adds or
  changes, failing the PR on a hit or on a resolver that exits non-zero: a
  newer, non-prerelease release that has been out for three hours, carries a
  Linux-looking asset and is not numbered lower lands the app in the "picked
  an old release" alert. When those releases are other products or another
  channel, set `update.stale_ignore` in `flatpark.yml` to a regex matching
  their tag or release name (`'Nightly|Beta'`, `'^(?!ffmpeg-full-)'`), with a
  comment saying why. Check locally with
  `printf '%s\t%s\n' <id> "$(cd registry/<id> && ./resolve-update.sh | tr -d '\n')" > /tmp/r.tsv && node scripts/update/check-stale.mjs /tmp/r.tsv`.
- Use `${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"}` on GitHub API
  calls; unauthenticated runs are rate-limited and fail.
- GitHub release assets carry `digest` (`sha256:…`) and `size` in the API, so a
  first pin by hand doesn't need the download either.

Templates:

```sh
#!/usr/bin/env bash
# GitHub releases
set -euo pipefail
repo="owner/name"
rel="$(curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
        "https://api.github.com/repos/$repo/releases/latest")"
version="$(jq -r '.tag_name | ltrimstr("v")' <<<"$rel")"
url="$(jq -r '.assets[] | select(.name | test("linux-x86_64\\.tar\\.gz$")) | .browser_download_url' <<<"$rel" | head -n1)"
date="$(jq -r '.published_at' <<<"$rel" | cut -c1-10)"
[ -n "$version" ] && [ -n "$url" ] || { echo "failed to resolve release" >&2; exit 1; }
jq -n --arg v "$version" --arg d "$date" --arg u "$url" \
  '{version:$v, releaseDate:$d, sources:[{filename:"app.tar.gz", url:$u}]}'
```

```sh
#!/usr/bin/env bash
# A vendor endpoint that reports the version
set -euo pipefail
version="$(curl -fsSL https://vendor.example/latest.txt)"
jq -n --arg v "$version" \
  '{version:$v, sources:[{filename:"app.deb", url:("https://vendor.example/app-"+$v+"_amd64.deb")}]}'
```

Run it locally with `cd registry/<id> && ./resolve-update.sh` and check that
the URL it prints downloads.

### What an update changes

Three triggers run the same steps:

- **Push:** upstream's release workflow calls FlatPark's hook, and
  `upstream-publish.yml` hands that one app to `update-app.yml` within minutes.
- **Pull:** `update-check.yml` runs every resolver twice a day (06:17 and 18:17
  UTC) and catches everything else.
- **By hand:** `gh workflow run update-app.yml -f app_id=<app-id>` updates one
  app now. Use it when the sweep missed a release, typically one whose Linux
  asset was uploaded after the sweep ran. It also settles that app's CI alerts: a
  resolver that works again drops its row from the sweep's resolver-failure
  issue, and a payload that unpacks closes its "no longer unpacks" issue.

The steps:

1. Run `resolve-update.sh`. If its `version` equals the newest `<release>` in
   the metainfo, stop.
2. `scripts/update/update-pins.mjs` downloads every source, computes its SHA-256 and
   size, rewrites the managed block and prepends a `<release>` to the metainfo.
   **These two files are the only ones an update touches.**
3. `check-apply-extra.sh` unpacks the new download with the app's
   `apply_extra.sh`. If that fails, the app keeps its old pin and an alert issue
   is opened. If only the download failed, the pin is skipped quietly and the
   next run tries again.
4. A PR is opened and merged by CI without review, as long as the diff touches
   only those two files (a resolver that writes anywhere else stops the merge).
   `publish.yml` then rebuilds only the changed apps, signs the repo and
   uploads it. Some updates wait for a tester instead; see below.
5. Users get the update on their next `flatpak update`, which downloads the new
   file and runs `apply_extra.sh` again.

**Updates that wait for a tester.** An unpack check does not show whether the
app still starts, and for some apps a broken update costs more than a late one.
`scripts/update/needs-review.sh` holds two kinds back from the merge:

- Every update of an app with `review: "<reason>"` under `update:`. Use it when
  the package fills in Debian, RPM or wheel libraries beside upstream's build
  (a new version can need different ones), or when the app keeps passwords,
  encryption keys, or syncs and uploads the user's files.
- A major version: the first number of the newest `<release>` went up
  (`1.9` → `2.0`, `0.9` → `1.0`, `2026.12` → `2027.1`). Nothing else is compared.
  When that number moves on every release (a browser's `158` → `159`, a bare
  build number, a timestamp), set `major_review: false` under `update:`.

Such an update gets a PR of its own on `auto/review-<app-id>` with the
`needs-testers` label, which publishes its build to a
[test repository](../reviewers/triage.md#opening-a-test-build). CI never merges
it; a person merges it after testing, and that merge publishes as usual. The
next version upstream refreshes the same PR, unless someone has pushed to the
branch (they get a comment instead). Closing the PR without merging skips that
version; the following one opens a new PR.

**When upstream sends the update PR itself.** Some upstreams open a FlatPark PR
from their release workflow that carries more than the pins: release notes,
screenshots, a changed `finish-args`. The pin refresh would race that PR and
ship the release without them. Set `auto: false` under `update:` with a comment
saying why; both triggers then skip the app and the upstream PR is reviewed and
merged by hand. Keep the resolver: when the upstream PR doesn't come,
`FORCE=1 ./scripts/update/check-updates.sh <id>` runs it anyway.

`debian-pins.yml` re-pins the managed Debian blocks on its own schedule, because
Debian deletes a superseded package from its pool and new installs would fail
on the download while the app itself hasn't changed.

### Bundled downloads

A second download that has its own releases (a tool such as `uv` or `yt-dlp`, a
Node.js runtime, a Python wheel) is kept current by the app's own resolver:

- Put its `extra-data` sources in the `MANAGED EXTRA-DATA` block, and the
  comment saying what it is for above the block (comments inside it are lost
  on the next update).
- `resolve-update.sh` resolves it with the app and appends it to `sources`.
  The app's own source comes **first**: the stale-release check reads the
  first GitHub download. A download for several arches gets one source per
  arch, each with `arch` and the same `filename`.
- Choose its release as tightly as the app's: the newest stable release, a
  release line (`2.2.x`, Node.js 24 LTS) when the app is only checked against
  that one, an exact asset name.
- A download that is not a GitHub release asset reports `sha256` (Node.js's
  `SHASUMS256.txt`, PyPI's `digests`) or at least `size` (a SHA-1 is not a
  pin); without either, a new release behind a new URL is not noticed while
  the app's version stands still.
- When only such a download moved, update-pins re-pins it and adds no
  `<release>`: the app's version is the same.

Leave a download out of the block when its version is held on purpose, and say
why in a manifest comment (an ABI the app's code needs, a release that broke
it).

### Limits

What follows from extra-data, and what to do instead:

- **No source builds.** An official release makes them unnecessary, and they
  would cost CI time and storage on every update. When there is no usable
  official release, the app can come from a [build repository](#build-repositories)
  instead.
- **A library or tool the runtime lacks:** an [existing prebuilt stack](prebuilt.md#the-stacks)
  first, else a second extra-data download (an upstream binary, a Debian
  package) or a new stack ([the order](prebuilt.md#when-to-use-one)).
  Don't compile it into `/app`.
- **Nothing remote lands in `/app`.** `/app` is stored in FlatPark's
  repository, so it holds only the package's own files from `registry/<id>/`
  and the `ayatana-stack` archive. Every other byte from elsewhere, prebuilt
  stacks included, is extra-data; don't commit a vendor binary or data file to
  `registry/<id>/` either. See [remote bytes in `/app`](#remote-bytes-in-app)
  for the exceptions.
- **The download must be a stable public URL with fixed bytes.** A URL that
  always serves "the latest" changes under the pin and fails installs until it
  is re-pinned; resolve it to a versioned URL. A CDN that serves different bytes
  per region breaks installs in some regions.
- **Nothing exported comes from the payload.** Desktop entry, icon, metainfo and
  D-Bus service files are ours, written at build time.
- **The payload runs unmodified.** Open-source apps get nothing injected and no
  file changed. Closed-source apps may, when nothing else works, and the
  metainfo says what and why. See the [packaging levels](../project/trust.md#packaging-changes).
- **One runtime major for the whole catalog.** An app that only works on an
  older runtime is not listed until it works on the current one. That
  includes a payload built against an older runtime's libraries or Python
  (extension modules for its Python version): ask upstream for a build for
  the current one.

### Remote bytes in `/app`

The only remote source built into `/app` is the
[`ayatana-stack`](prebuilt.md#archive-module-or-extra-data) archive: a tray
library in dozens of apps, stored once. Any other needs the project owner's
approval, and is listed here and explained in a comment above the source in
the manifest:

| App | What lands in `/app` | Why |
|---|---|---|
| [GSE Profiler](../../registry/io.github.todevelopers.GseProfiler/io.github.todevelopers.GseProfiler.yml) | `systemd-python` (PyPI sdist, built) and `pathspec` (PyPI wheel) | Merged before the rule; to be reworked |

### Build repositories

Some apps people want can't be pinned straight from upstream:

- upstream publishes no Linux release package;
- the Linux build is hard enough to assemble that it needs its own pipeline;
- the only Linux install path is an installer someone maintains on their own.

Such an app can come from a separate public repository that produces the
release. It is usually named `<app>-release`, but any name will do, and it does
not have to belong to the `flatpark` organization. It builds or bundles the
app the way upstream does, with upstream's binaries or source unmodified and
within upstream's licence, and publishes versioned releases. The existing
[closed-source adaptation rules](../project/trust.md#packaging-changes)
also apply to builds from these repositories. The package pins
those releases as extra-data, like any vendor download. Adding one needs a
maintainer's agreement first.

Upstream doesn't know these builds exist, so their problems must never land on
upstream's tracker:

- `website` and the metainfo `homepage` stay upstream's official site.
- `source_url`, and the metainfo `vcs-browser` and `help`, point at the build
  repository, `help` at its issues. If it takes no issues, `help` points at
  [FlatPark's tracker](https://github.com/flatpark/flatpark/issues). They
  never point at upstream. `bugtracker` is FlatPark's prefilled bug form, as
  for every package.
- Drop other links that send users to upstream for help, such as a forum or a
  chat FAQ. Links for taking part in the upstream project, such as translation
  or donation, can stay.
- The description says it is not upstream's build and names the repository
  that makes it.
- `catalog.stars_repo` names upstream's repository, so the site shows
  upstream's stars, not the build repository's.

Bugs that turn out to be upstream's are reported upstream by the build
repository's maintainer, not by sending users there.

| App | Build repository | Why |
|-----|------------------|-----|
| [AyuGram](../../registry/com.ayugram.desktop/com.ayugram.desktop.metainfo.xml) | [jing2uo/ayugram-release](https://github.com/jing2uo/ayugram-release) | no official Linux build |
| [OpenModelica](../../registry/org.openmodelica.OpenModelica/org.openmodelica.OpenModelica.metainfo.xml) | [rhgKc2yp/OMEdit-release](https://github.com/rhgKc2yp/OMEdit-release) | assembles the official Debian packages, simulation toolchain dependencies and FMI/SSP schemas |
| [Ghostty](../../registry/com.mitchellh.ghostty/com.mitchellh.ghostty.metainfo.xml) | [tuna-os/blueshell](https://github.com/tuna-os/blueshell) | no official Linux build |
| [DaVinci Resolve](../../registry/com.blackmagic.Resolve/com.blackmagic.Resolve.metainfo.xml), [Studio](../../registry/com.blackmagic.ResolveStudio/com.blackmagic.ResolveStudio.metainfo.xml) | [night199uk/resolve-flatpak](https://github.com/night199uk/resolve-flatpak) | the Linux installer is a personally maintained one |
| [Game Jolt](../../registry/com.gamejolt.GameJolt/com.gamejolt.GameJolt.metainfo.xml) | [jedace07/com.gamejolt.GameJolt](https://github.com/jedace07/com.gamejolt.GameJolt) | official download links expire after 24 hours, so the installer requests a fresh link on first launch |
| [Beremiz](../../registry/org.beremiz.Beremiz/org.beremiz.Beremiz.metainfo.xml) | [rhgKc2yp/beremiz-release](https://github.com/rhgKc2yp/beremiz-release) | bundles the unmodified sources, MatIEC, Python dependencies and C compiler independently of the official Snap |
| [Hermes Light](../../registry/com.nousresearch.hermes-light/com.nousresearch.hermes-light.metainfo.xml) | [tunix/hermes-desktop-light](https://github.com/tunix/hermes-desktop-light) | upstream has no Linux desktop release; builds the remote-only Electron client from upstream tags |
| [VLC Nightly](../../registry/org.videolan.VLCNightly/org.videolan.VLCNightly.metainfo.xml) | [jing2uo/vlc-nightly-release](https://github.com/jing2uo/vlc-nightly-release) | builds VLC's development branch, not the stable release |
| [Taobao](../../registry/com.taobao.Taobao.Desktop/com.taobao.Taobao.Desktop.metainfo.xml) | [jiesou/taobao-linux-release](https://github.com/jiesou/taobao-linux-release) | Windows-only client adapted to Linux Electron; closed-source changes are declared in `packaging:` |
| [FFmpeg](../../registry/org.ffmpeg.FFmpeg/org.ffmpeg.FFmpeg.metainfo.xml) | [flatpark/prebuilt](https://github.com/flatpark/prebuilt) | uses the same `ffmpeg-full` [stack](prebuilt.md#the-stacks) as other packages, exposed as a CLI |

Two related cases are not app rebuilds: [PJe-Calc](../../registry/br.jus.trt8.PJeCalc/flatpark.yml)
uses [LLawli/pjecalc-flatpak](https://github.com/LLawli/pjecalc-flatpak)
as a mirror of the unchanged installer (the official server only serves
Brazil); [Assinador Serpro](../../registry/br.gov.serpro.desktop.assinador/flatpark.yml)
follows releases tested with a physical token by
[LLawli/assinador-serpro-flatpak](https://github.com/LLawli/assinador-serpro-flatpak),
but downloads the installer directly from Serpro.
