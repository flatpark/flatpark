---
description: What an app needs before it can be listed, and when an app already on Flathub can be.
order: 1
---

# Can it be packaged?

Check these before writing anything. An app can be listed when:

- **Upstream publishes an official build that runs on Linux** at a stable
  public URL, not behind a login: a tarball, zip, `.deb`, `.rpm`, AppImage, a
  bare executable, or a package or installer it can be extracted from
  ([formats](formats/README.md)).
- **Its main feature works in a Flatpak.** It doesn't depend on a host toolchain
  or service the sandbox can't reach, or on a capability Flatpak can't grant.
- **It runs on the current runtime** listed in
  [batch changes](../reviewers/batch-changes.md#current-runtimes).
- **It may be downloaded and used**, and has a legitimate purpose. Closed-source
  apps are welcome.
- **It isn't already on Flathub from its own developer** (unless the developer
  asks), and if a third party packages it there, that package is missing a
  feature, has fallen behind or has stopped working
  ([below](#apps-already-on-flathub)).
- **It hasn't been de-listed or declined.** Apps in
  [de-listed apps](../reference/delisted.md) come back only on the condition
  their section names. A developer who [declined](../reference/delisted.md#declined)
  or [didn't back](../reference/delisted.md#upstream-didnt-back-it) the listing
  is not asked again; only their own public yes brings the app back.

The toolkit doesn't matter (Electron and Tauri apps are welcome), the licence
doesn't matter, and neither does how the app was written: an app is judged by
what it does, not by whether someone calls it AI-made
([listing policies](../project/policies.md)).

## Apps already on Flathub

- **The developer publishes it on Flathub themselves** (the app is verified
  there, or upstream maintains the Flathub manifest): we don't package it
  again. If the developer asks us to, we do; the developer decides about their
  own app.
- **A third party packages it on Flathub:** we can package it when that
  package falls short:
  - it is missing or breaks a feature;
  - it has fallen far behind upstream, or no longer works at all.

  The reason goes in the PR and in
  [apps also on Flathub](../reference/flathub-overlap.md), and the app's
  description says how our package differs from the Flathub one.
- **An app already on FlatPark that later appears on Flathub** stays if its
  developer approved the FlatPark listing, unless the developer asks for it to
  be removed. If we packaged it without the developer's approval and the
  developer publishes it on Flathub, we de-list it; a credible third-party
  package there is weighed case by case
  ([de-listing](../project/policies.md#de-listing)).

## For agents

### Checking

- **Flathub:** search [flathub.org](https://flathub.org) by the app's **name**,
  not a guessed id; ids differ more often than expected. Then:

  ```sh
  curl -s -o /dev/null -w '%{http_code}\n' https://flathub.org/api/v2/appstream/<id>   # 404 = not there
  curl -s https://flathub.org/api/v2/verification/<id>/status                         # "verified": true = the developer's
  ```

  A Flathub manifest repository whose commits come from upstream's maintainers
  counts as the developer's own even without the badge.
- **The download:** find the official one, on the vendor's site or the
  project's releases. A mirror, a personal account or a third-party repack
  doesn't qualify. One exception: when the vendor's own links carry a
  signature that expires (so they can't be pinned), a distribution's partner
  repository that carries the vendor's file byte for byte (same sha256) under
  a versioned URL may be used. The resolver still takes the version from the
  vendor's page, and the manifest says why (`cn.wps.linux`).
- **What the binary needs:** unpack it and read `readelf -d` on the main binary
  ([choosing a format](formats/README.md#choosing-the-runtime)); a JAR, a
  Python app or a web app needs its interpreter or engine instead
  ([by stack](solutions/by-stack.md)).
- **Upstream's tracker:** search its issues for Flatpak and Flathub. A
  maintainer's earlier answer often names the real blocker.

### Maintenance cost

Packageable isn't the same as worth keeping. Before packaging, list the
downloads besides the app's own, per arch, and what moves each one:

- One with its own releases is a [bundled download](basics.md#bundled-downloads)
  in the managed block, and updates itself.
- A set held to one release outside the block moves by hand, all at once, and
  every bump means reviewing the whole set.
- A Python app without a self-contained upstream build needs a wheel for
  each dependency missing from the payload and runtime, on each arch and the
  runtime's Python; PyQt or PySide must also match the Qt libraries they use
  ([Python](solutions/by-stack.md#python)).

Stop and ask the packager before packaging when any of these is in view: pins
that move by hand together, a dependency that would have to be built, a Python
or Qt version the runtime doesn't have, or more than one workaround
([playbook rule 5](playbook.md#0-rules-read-every-time)). If they go ahead, the
PR body says what the upkeep is and why the app is worth it, and a manifest
comment above the affected sources (above the managed block for managed ones)
says what moves them together.

### What doesn't work in the sandbox

These have stopped listings. When the main feature needs one of them, the app
isn't listed; when only a side feature does, the app can be, and its
description says what doesn't work.

- **A host toolchain or runtime as the main feature:** an IDE that needs the
  host's own SDK, a front end for host `qemu`. A read-only grant of the host
  tree doesn't help.
- **Capabilities:** packet capture and VPNs need `CAP_NET_RAW` or
  `CAP_NET_ADMIN`, which Flatpak never grants. A proxy client's TUN mode can't
  work; its local proxy port can. Its system-proxy switch doesn't work either:
  `gsettings` inside the sandbox writes a private keyfile, not the host's
  dconf. Such a client is listed only with the first paragraph of its
  description saying it works as a manual local-port proxy, and nothing
  claiming TUN or system proxy works.
- **Its own sandbox, built on namespaces:** Flatpak blocks the mount and
  namespace syscalls an app's own `bwrap` or minijail needs, whatever the
  permissions. Chromium-based apps use zypak instead; others have to turn their
  sandbox off (closed-source only, declared) or do without the feature.
- **Managing the host:** the sandbox hides the host's processes, settings and
  packages. An app whose main feature doesn't work even with [host
  commands](permissions.md#running-commands-on-the-host) allowed isn't listed.
- **An open-source app that needs code injected or files changed** to work.
  The fix belongs upstream; it isn't listed until then.

### The app id

- **Use upstream's own identifier** when it has one: the id of its own Flatpak,
  or a Tauri app's `identifier` in `tauri.conf.json`. Then our package and any
  upstream one are the same application, not two rival ones.
- Otherwise reverse-DNS of the project's home: `io.github.<owner>.<App>` for a
  GitHub project, the vendor's domain for a company.
- **A rename is a new package.** A Flatpak ref is keyed on the id. Add the new
  id as its own directory; the PR that removes the old one (the same PR is
  fine, since a publish builds the new app before it marks the old one) gives
  it an end-of-life entry with `rebase: <new id>`
  ([end of life](../reference/infrastructure.md#end-of-life)). Users of the old
  id are then moved to the new one, data included, on their next
  `flatpak update`. A different app that replaces this one is not a rename: it
  gets no `rebase`, and its install command goes in the entry's `reason`. An
  approval carries over; cite the original link in the new
  [approvals](../reference/upstream-approvals.md) row.
- An id containing someone else's trademark (`com.youtube.…`) is avoided even if
  upstream uses it; pick a neutral one.

### Content and licences

- **Closed source** is fine with `policy.proprietary: true`, as long as the
  licence allows downloading from the vendor for personal use.
- **Downloaders and streaming clients** are not held to a copyright review.
  An app that can find, stream or download content its rights holders haven't
  licensed (a music client using third-party sources, a video downloader) is
  fine when it is openly published on its own repository, such as GitHub, and
  users download its official releases there. FlatPark doesn't review what the
  sources it reaches carry; the PR says that the app carries this copyright
  risk. It is de-listed at once when a rights holder sends us a clear notice
  asking for removal, or when upstream receives a DMCA or similar takedown
  ([de-listing](../project/policies.md#de-listing)).
- **Piracy, malware and trademark impersonation** are never listed. Piracy here
  means an app whose own download is an unlicensed copy, such as a cracked
  build or a repack, or a project already taken down for infringement; not a
  client that can reach unlicensed content.
- **Security testing tools** (scanners, proxies, exploit frameworks, web-shell
  managers) are fine. Malware here means hidden behavior that harms the person
  installing the app, not what a tool can do to other systems.
